#!/usr/bin/env node
// Automated end-to-end TCP protocol, fragmentation, Telnet IAC, spectator,
// malformed-input, policy, and bot-match test suite for NETPLAY.BAS.

import { analyzeGrid, opening } from "./puzzle.mjs";
import net from "node:net";
import assert from "node:assert/strict";
import { checkCoalescedTrace, timingTrace, watchTiming } from "./turn_gap.mjs";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn, execFile, execFileSync } from "node:child_process";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);
const NETPLAY = process.argv[2];
if (!NETPLAY) {
  console.error("Usage: node test/test_netplay.mjs <path-to-netplay-binary>");
  process.exit(2);
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

function check(cond, label) {
  if (!cond) throw new Error(label);
}

// Bind to port 0 so the OS picks a free port, then release it for the server.
function freePort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.unref();
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close((err) => (err ? reject(err) : resolve(port)));
    });
  });
}

function waitForExit(proc, ms = 5000) {
  if (proc.exitCode !== null || proc.signalCode !== null) return Promise.resolve();
  return Promise.race([
    new Promise((resolve) => proc.once("exit", resolve)),
    sleep(ms),
  ]);
}

class LineClient {
  constructor(port) {
    this.port = port;
    this.lines = [];
    this.all = []; // every line, kept in order
    this.chunks = []; // raw TCP data events and the lines completed in each
    this.waiters = [];
    this.buf = "";
    this.closed = false;
  }

  connect() {
    return new Promise((resolve, reject) => {
      this.sock = net.createConnection({ host: "127.0.0.1", port: this.port }, resolve);
      this.sock.on("error", reject);
      this.sock.on("data", (chunk) => {
        const eventLines = [];
        this.buf += chunk.toString("latin1");
        while (true) {
          const idx = this.buf.indexOf("\n");
          if (idx < 0) break;
          let line = this.buf.slice(0, idx);
          if (line.endsWith("\r")) line = line.slice(0, -1);
          this.buf = this.buf.slice(idx + 1);
          this.lines.push(line);
          this.all.push(line);
          eventLines.push(line);
          this._flushWaiters();
        }
        this.chunks.push({ event: this.chunks.length + 1, bytes: chunk.length, lines: eventLines });
      });
      this.sock.on("close", () => {
        this.closed = true;
        this._flushWaiters();
      });
    });
  }

  _flushWaiters() {
    for (let i = this.waiters.length - 1; i >= 0; i--) {
      const w = this.waiters[i];
      const matchIdx = this.lines.findIndex(w.pred);
      if (matchIdx >= 0) {
        const line = this.lines.splice(matchIdx, 1)[0];
        clearTimeout(w.timer);
        this.waiters.splice(i, 1);
        w.resolve(line);
      }
    }
  }

  waitFor(pred, label, timeoutMs = 4000) {
    const idx = this.lines.findIndex(pred);
    if (idx >= 0) {
      return Promise.resolve(this.lines.splice(idx, 1)[0]);
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        reject(new Error(`Timeout waiting for ${label}; buffered=${JSON.stringify(this.lines.slice(-8))}`));
      }, timeoutMs);
      this.waiters.push({ pred, resolve, timer });
    });
  }

  async until(pred, label, timeoutMs = 5000) {
    const end = Date.now() + timeoutMs;
    while (!pred()) {
      if (Date.now() > end) throw new Error(`Timeout: ${label}; last=${JSON.stringify(this.all.slice(-8))}`);
      await sleep(10);
    }
  }

  sendRaw(bufOrStr) {
    this.sock.write(bufOrStr);
  }

  close() {
    if (this.sock) this.sock.destroy();
  }
}

async function startServer(extraArgs = []) {
  let port = await freePort();
  let retried = false;
  for (;;) {
    const args = ["--serve", String(port), ...extraArgs];
    const proc = spawn(NETPLAY, args, { stdio: ["ignore", "pipe", "pipe"] });
    let out = "";
    proc.stdout.on("data", (d) => (out += d.toString()));
    proc.stderr.on("data", (d) => (out += d.toString()));
    const deadline = Date.now() + 15000;
    let outcome = "timeout";
    while (Date.now() < deadline) {
      if (out.includes("LISTENING ON PORT")) {
        return { proc, port, getOut: () => out };
      }
      if (proc.exitCode !== null || proc.signalCode !== null) {
        outcome = "exit";
        break;
      }
      await sleep(50);
    }
    if (outcome === "timeout") {
      const beforeExit = proc.exitCode;
      const beforeSignal = proc.signalCode;
      const captured = out;
      proc.kill();
      await waitForExit(proc);
      throw new Error(
        `Server did not start listening in time ` +
        `(beforeKill exit=${beforeExit} signal=${beforeSignal}; ` +
        `afterKill exit=${proc.exitCode} signal=${proc.signalCode}; ` +
        `args=${args.join(" ")}): ${captured.length ? captured : "(no output)"}`
      );
    }
    if (!retried && out.includes("failed to open TCP host")) {
      console.log(`[info] port ${port} was not free; picking another free port once`);
      retried = true;
      port = await freePort();
      continue;
    }
    throw new Error(
      `Server exited early (exit=${proc.exitCode} signal=${proc.signalCode}; ` +
      `args=${args.join(" ")}): ${out.length ? out : "(no output)"}`
    );
  }
}

async function testPolicy() {
  const { stdout } = await execFileAsync(NETPLAY, ["--test-policy"]);
  const out = stdout.trim();
  if (!out.includes("PASS")) throw new Error(`Policy self-test failed: ${out}`);
  console.log(`[ok] ${out}`);
}

// The host binds every interface, so a connection to this machine's own
// non-loopback address reaches it with a non-loopback peer address. The
// default policy must close it without sending a byte.
async function testLoopbackPolicyLive() {
  const addr = Object.values(os.networkInterfaces())
    .flat()
    .find((i) => i.family === "IPv4" && !i.internal && !i.address.startsWith("169.254."))?.address;
  if (!addr) throw new Error("no non-loopback IPv4 address: cannot check the accept policy");
  const srv = await startServer(["--seed", "5"]);
  const port = srv.port;
  try {
    const got = await new Promise((resolve, reject) => {
      let bytes = 0;
      const sock = net.createConnection({ host: addr, port, localAddress: addr });
      const timer = setTimeout(() => reject(new Error("policy left a non-loopback peer connected")), 5000);
      sock.on("data", (d) => (bytes += d.length));
      sock.on("error", () => {});
      sock.on("close", () => {
        clearTimeout(timer);
        resolve(bytes);
      });
    });
    if (got !== 0) throw new Error(`non-loopback peer received ${got} bytes`);
    await sleep(100);
    if (!srv.getOut().includes("[drop] non-allowed peer before HELLO")) {
      throw new Error(`no drop record: ${srv.getOut()}`);
    }
    const ok = new LineClient(port);
    await ok.connect();
    await ok.waitFor((l) => l === "HELLO qbarrage 1", "loopback HELLO after a drop");
    ok.close();
    console.log("[ok] live non-loopback peer closed before HELLO; loopback peer still served");
  } finally {
    srv.proc.kill();
    await waitForExit(srv.proc);
  }
}

async function testProtocolAndFuzz() {
  const srv = await startServer(["--seed", "4242", "--win-score", "1"]);
  const port = srv.port;
  const c1 = new LineClient(port);
  const c2 = new LineClient(port);
  const spec = new LineClient(port);
  try {
    await c1.connect();
    await c1.waitFor((l) => l === "HELLO qbarrage 1", "c1 HELLO");
    await c1.waitFor((l) => l === "SEAT 1", "c1 SEAT 1");

    await c2.connect();
    await c2.waitFor((l) => l === "HELLO qbarrage 1", "c2 HELLO");
    await c2.waitFor((l) => l === "SEAT 2", "c2 SEAT 2");

    // Both receive full skyline and TURN 1
    await c1.waitFor((l) => l === "SEED 4242", "c1 SEED");
    await c1.waitFor((l) => l.startsWith("SKY "), "c1 SKY");
    await c1.waitFor((l) => l === "SKYEND", "c1 SKYEND");
    await c1.waitFor((l) => l.startsWith("POS 1 "), "c1 POS 1");
    await c1.waitFor((l) => l.startsWith("POS 2 "), "c1 POS 2");
    await c1.waitFor((l) => l.startsWith("WIND "), "c1 WIND");
    await c1.waitFor((l) => l === "TURN 1", "c1 TURN 1");
    await c2.waitFor((l) => l === "TURN 1", "c2 TURN 1");

    // Spectator joins as 3rd connection
    await spec.connect();
    await spec.waitFor((l) => l === "HELLO qbarrage 1", "spec HELLO");
    await spec.waitFor((l) => l === "SPEC", "spec SPEC");
    await spec.waitFor((l) => l === "SKYEND", "spec SKYEND");
    spec.sendRaw("FIRE 45 50\n");
    await spec.waitFor((l) => l.startsWith("ERR "), "spec FIRE rejected");

    // Fragmented TCP delivery (byte-by-byte PING)
    for (const ch of ["P", "I", "N", "G", "\r", "\n"]) {
      c1.sendRaw(ch);
      await sleep(15);
    }
    await c1.waitFor((l) => l === "PONG", "fragmented PING -> PONG");

    // Telnet IAC WILL/DO + SB..SE subnegotiation stripped cleanly before HELP
    const iacPlusHelp = Buffer.concat([
      Buffer.from([0xff, 0xfb, 0x01, 0xff, 0xfd, 0x18]),
      Buffer.from([0xff, 0xfa, 0x18, 0x00, 0x58, 0x54, 0x45, 0x52, 0x4d, 0xff, 0xf0]),
      Buffer.from("HELP\r\n", "ascii"),
    ]);
    c1.sendRaw(iacPlusHelp);
    await c1.waitFor((l) => l.startsWith("INFO COMMANDS:"), "Telnet IAC+SB stripped -> HELP");

    // Live ASCII MAP, STATUS and RULES commands
    c1.sendRaw("MAP\n");
    await c1.waitFor((l) => l.includes("QBARRAGE SKYLINE"), "MAP header");
    c1.sendRaw("STATUS\n");
    await c1.waitFor((l) => l.startsWith("INFO STATUS ROUND=1 TURN=P1 "), "STATUS info");
    // Unasked RULE lines are never sent (keeps old strict clients working)
    check(!c2.all.some((l) => l.startsWith("RULE ")), "c2 saw no unasked RULE lines");
    check(!spec.all.some((l) => l.startsWith("RULE ")), "spec saw no unasked RULE lines");
    c1.sendRaw("RULES\n");
    await c1.waitFor((l) => l === "RULE end", "c1 RULES end");
    check(!c2.all.some((l) => l.startsWith("RULE ")), "RULES reply goes only to requester");

    // Chat and NAME
    c1.sendRaw("NAME Alice\n");
    await c2.waitFor((l) => l === "INFO P1 IS Alice", "NAME broadcast");
    c1.sendRaw("SAY hello rooftop\n");
    await c2.waitFor((l) => l === "SAY 1 hello rooftop", "SAY broadcast");

    // Malformed lines -> ERR and server stays alive
    const badInputs = [
      ["BOGUS 123\n", "unknown command"],
      ["FIRE 95 50\n", "range: angle 0..90 power 1..100"],
      ["FIRE 45 0\n", "range: angle 0..90 power 1..100"],
      ["FIRE abc 50\n", "angle and power must be integers"],
      ["FIRE 45\n", "usage: FIRE angle power"],
      ["FIRE 45 50 60\n", "angle and power must be integers"],
      ["SAY " + "A".repeat(130) + "\n", "line exceeds 120 bytes"],
      ["SAY hi\x07there\n", "non-printable byte in line"],
      ["SAY \x1b[31mred\n", "non-printable byte in line"],
      ["NAME a\x00b\n", "non-printable byte in line"],
    ];
    for (const [payload, why] of badInputs) {
      const from = c1.all.length;
      c1.sendRaw(payload);
      await c1.until(() => c1.all.length > from, `reply to ${JSON.stringify(payload)}`);
      check(c1.all[from] === `ERR ${why}`, `${JSON.stringify(payload)} got "${c1.all[from]}", not "ERR ${why}"`);
    }
    // Out-of-turn fire from seat 2
    c2.sendRaw("FIRE 45 50\n");
    await c2.waitFor((l) => l === "ERR not your turn", "ERR on out-of-turn fire");

    // Valid FIRE from seat 1 -> SHOT, IMPACT, CRATER/OFF, TURN 2 received by all including spectator
    c1.sendRaw("FIRE 45 55\n");
    await c1.waitFor((l) => l === "SHOT 1 45 55", "c1 SHOT");
    await spec.waitFor((l) => l === "SHOT 1 45 55", "spec SHOT");
    const imp = await c1.waitFor((l) => l.startsWith("IMPACT "), "c1 IMPACT");
    if (!imp.endsWith("OFF")) {
      await c1.waitFor((l) => l.startsWith("CRATER "), "c1 CRATER");
    }
    await c2.waitFor((l) => l === "TURN 2" || l.startsWith("SCORE "), "turn advance or score");

    // Clean QUIT by Seat 1 must notify Seat 2 and end match cleanly
    c1.sendRaw("QUIT\n");
    await c1.waitFor((l) => l.startsWith("BYE "), "c1 BYE");
    await c2.waitFor((l) => l === "BYE player 1 quit", "c2 notified of P1 QUIT");
    console.log("[ok] protocol v1, fragmentation, Telnet IAC+SB, MAP, spectator, injection, QUIT, and malformed-line tests passed");
  } finally {
    c1.close();
    c2.close();
    spec.close();
    srv.proc.kill();
    await waitForExit(srv.proc);
  }
}

// Terrain as a client sees it, rebuilt from every record received so far.
function terrainOf(lines) {
  const sky = new Uint8Array(640 * 400);
  for (const line of lines) {
    const [cmd, a, b, c] = line.split(" ");
    const [x, y, z] = [Number(a), Number(b), Number(c)];
    if (cmd === "SEED") sky.fill(0);
    if (cmd === "SKY") {
      for (let i = x; i < x + y; i++) for (let j = 0; j < z; j++) sky[j * 640 + i] = 1;
    }
    if (cmd === "CRATER") {
      for (let j = Math.max(0, y - z); j <= Math.min(399, y + z); j++)
        for (let i = Math.max(0, x - z); i <= Math.min(639, x + z); i++)
          if ((i - x) ** 2 + (j - y) ** 2 <= z * z) sky[j * 640 + i] = 0;
    }
  }
  return sky;
}

async function mapOf(client) {
  const from = client.all.length;
  client.sendRaw("MAP\n");
  await client.until(() => client.all.slice(from).some((l) => /^INFO =+$/.test(l)), "end of MAP");
  return client.all.slice(from).filter((l) => /^INFO [.#12]{64}$/.test(l)).map((l) => l.slice(5));
}

async function testWatchersNeverPlay() {
  const srv = await startServer(["--seed", "4242", "--vs-ai", "1", "--win-score", "2", "--seat-wait", "1"]);
  const port = srv.port;
  const early = new LineClient(port), player = new LineClient(port), late = new LineClient(port);
  try {
    // A watcher alone, for longer than the seat wait, starts nothing
    await early.connect();
    early.sendRaw("WATCH\n");
    await early.waitFor((l) => l === "SPEC", "early SPEC");
    await sleep(1400);
    early.sendRaw("STATUS\n");
    await early.waitFor((l) => l === "INFO STATUS WAITING FOR PLAYERS", "no round without a player");
    check(!early.all.some((l) => /^(SEAT|SEED|TURN)/.test(l)), "watcher saw no seat and no round");

    // Questions do not claim a seat; silence does, after the wait
    await player.connect();
    player.sendRaw("PING\nHELP\n");
    await player.waitFor((l) => l === "PONG", "PONG while pending");
    check(!player.all.some((l) => l.startsWith("SEAT")), "PING and HELP do not take a seat");
    await player.waitFor((l) => l === "SEAT 1", "silent telnet player seated");
    await early.waitFor((l) => l === "TURN 1", "round starts for the early watcher");
    player.sendRaw("WATCH\n");
    await player.waitFor((l) => l === "ERR match already started", "a seated player cannot leave the seat mid-round");

    // Throw until the skyline has a crater and the round is still open
    for (let i = 0; i < 6; i++) {
      const last = player.all.map((l) => l.split(" ")[0]);
      if (last.lastIndexOf("CRATER") > last.lastIndexOf("SEED")) break;
      const turns = player.all.filter((l) => l === "TURN 1").length;
      player.sendRaw("FIRE 80 30\n");
      await player.until(() => player.all.filter((l) => l === "TURN 1").length > turns, "turn comes back");
    }

    // A late watcher gets the damaged skyline in one piece
    await late.connect();
    late.sendRaw("WATCH\n");
    await late.waitFor((l) => /^TURN /.test(l), "late snapshot");
    const kinds = late.all.filter((l) => !/^(HELLO|INFO|SPEC)/.test(l)).map((l) => l.split(" ")[0]);
    check(/^SEED,ROUND,(SKY,)+(CRATER,)+SKYEND,POS,POS,WIND,SCORE,TURN$/.test(kinds.join()), `snapshot order: ${kinds}`);
    check(Buffer.compare(terrainOf(late.all), terrainOf(player.all)) === 0, "late terrain equals the player's");
    const [seen, truth] = [await mapOf(late), await mapOf(player)];
    check(truth.length === 16 && seen.join() === truth.join(), "server maps agree");
    const sky = terrainOf(late.all);
    truth.forEach((row, r) => [...row].forEach((ch, c) => {
      if (ch === "#" || ch === ".") check((ch === "#") === (sky[(15 - r) * 22 * 640 + c * 10 + 5] === 1), "terrain matches the server map");
    }));

    // Watchers leave; seat, score and turn do not move
    const status = async () => {
      player.sendRaw("STATUS\n");
      return (await player.waitFor((l) => l.startsWith("INFO STATUS ROUND"), "STATUS")).replace(/ REMAIN.*/, "");
    };
    const before = await status();
    early.sendRaw("QUIT\n");
    await early.waitFor((l) => l.startsWith("BYE"), "early BYE");
    late.close();
    await sleep(200);
    check((await status()) === before, "watchers leaving changes nothing");
    const round = Number(before.match(/ROUND=(\d+)/)[1]);
    const shots = player.all.filter((l) => l.startsWith("SHOT 1")).length;
    player.sendRaw("FIRE 80 30\n");
    await player.until(() => player.all.filter((l) => l.startsWith("SHOT 1")).length > shots, "player still throws");
    check(round >= 1 && !player.all.some((l) => l.startsWith("BYE")), "match still open");
    check(player.all.every((l) => l.length <= 120), "server lines stay within 120 bytes");
    console.log("[ok] watchers: no seat, no start, exact damaged skyline on late join, no effect on leaving");
  } finally {
    [early, player, late].forEach((c) => c.close());
    srv.proc.kill();
    await waitForExit(srv.proc);
  }
}

async function testSeatsStayReserved() {
  const srv = await startServer(["--seed", "9", "--seat-wait", "30"]);
  const port = srv.port;
  const all = [];
  const join = async (cmd) => {
    const c = new LineClient(port);
    all.push(c);
    await c.connect();
    c.sendRaw(cmd + "\n");
    return c;
  };
  try {
    for (let i = 0; i < 6; i++) await (await join("WATCH")).waitFor((l) => l === "SPEC", `watcher ${i + 1}`);
    await (await join("WATCH")).waitFor((l) => l === "BYE spectator seats are full", "seventh watcher turned away");
    const p1 = await join("PLAY");
    await p1.waitFor((l) => l === "SEAT 1", "PLAY seats at once");
    const p2 = await join("NAME Bo");
    await p2.waitFor((l) => l === "SEAT 2", "NAME seats at once");
    await all[0].waitFor((l) => l === "TURN 1", "watchers see the round");
    console.log("[ok] six watchers fill the gallery and both seats stay free for players");
  } finally {
    all.forEach((c) => c.close());
    srv.proc.kill();
    await waitForExit(srv.proc);
  }
}

async function testRealBotVsTelnetMatch() {
  const srv = await startServer(["--seed", "777", "--win-score", "1"]);
  const port = srv.port;
  const human = new LineClient(port);
  let botProc = null;
  try {
    await human.connect();
    await human.waitFor((l) => l === "SEAT 1", "human SEAT 1");

    // Launch real BASIC --bot client as Seat 2
    botProc = spawn(NETPLAY, ["--bot", `127.0.0.1:${port}`, "--tier", "3"], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const botExit = new Promise((r) => botProc.on("exit", r));

    await human.waitFor((l) => l === "SKYEND", "match SKYEND");
    let finished = false;
    let turns = 0;
    while (!finished && turns < 60) {
      const ev = await human.waitFor(
        (l) => l === "TURN 1" || l.startsWith("BYE "),
        "TURN 1 or BYE",
        6000
      );
      if (ev.startsWith("BYE ")) {
        finished = true;
        break;
      }
      turns++;
      human.sendRaw(`FIRE ${45 + (turns % 15)} ${50 + ((turns * 7) % 35)}\n`);
    }
    // A bot that crashed or stayed silent also ends the match, so look closer
    check(human.all.at(-1) === "BYE match complete", `match played to its end, not "${human.all.at(-1)}"`);
    const throws = human.all.filter((l) => l.startsWith("SHOT 2 ")).length;
    check(throws >= 1 && throws >= turns - 1, `the bot threw ${throws} times in ${turns} turns`);
    check((await Promise.race([botExit, sleep(4000)])) === 0, "bot exits cleanly after BYE");
    console.log(`[ok] full TCP match (telnet client vs BASIC --bot client) completed cleanly in ${turns} player turns`);
  } finally {
    human.close();
    if (botProc) {
      botProc.kill();
      await waitForExit(botProc);
    }
    srv.proc.kill();
    await waitForExit(srv.proc);
  }
}

async function playReference(port) {
  const { stdout } = await execFileAsync(process.execPath,
    ["tools/example-agent/agent.mjs", "127.0.0.1", String(port), "REF-AGENT"],
    { timeout: 15000 });
  check(stdout.includes("server closed: BYE match complete"), `agent did not finish: ${stdout}`);
}

async function playWithoutAiming(join) {
  const c = await join("PLAY", { wait: "SEAT 1" });
  for (let throws = 0; throws <= 20; throws++) {
    const event = await c.waitFor((l) => l === "TURN 1" || l.startsWith("BYE "), "control turn or end");
    if (event === "BYE match complete") return;
    check(event === "TURN 1" && throws < 20, `control failed to finish: ${c.all}`);
    c.sendRaw("FIRE 0 1\n");
  }
}

async function testExampleAgentVsServerAiAndKeepAlive() {
  const logDir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-log-"));
  // Same keep-alive seed sequence for both agents. Measured 6 wins vs 0.
  const seeds = [1337, 18939, 43899, 65999, 59317, 21526];
  const matches = seeds.length;
  const passes = (wins) => wins >= 4;
  async function series(control) {
    const file = path.join(logDir, `${control ? "control" : "ref"}.log`);
    const args = ["--seed", String(seeds[0]), "--win-score", "1", "--vs-ai", "2", "--keep-alive", "--log", file];
    await withServer(args, async (join, srv) => {
      for (let i = 0; i < matches; i++) {
        if (i) await sleep(400);
        if (control) await playWithoutAiming(join);
        else await playReference(srv.port);
      }
      // A fresh, silent connection should still get the first seat.
      if (!control) {
        await sleep(400);
        const c = await join();
        await c.waitFor((l) => l === "HELLO qbarrage 1", "keep-alive HELLO");
        await c.waitFor((l) => l === "SEAT 1", "keep-alive SEAT 1");
        c.sendRaw("QUIT\n");
      }
    });
    const log = fs.readFileSync(file, "utf8");
    const rounds = log.split(/^ROUND 1 /m).slice(1, matches + 1);
    check(rounds.length === matches, `missing rounds: ${log}`);
    return rounds.filter((round, i) => {
      check(round.startsWith(`SEED=${seeds[i]} `), `wrong keep-alive seed: ${round}`);
      const scores = round.match(/^SCORE .*$/gm) ?? [];
      check(/^SHOT 1 /m.test(round) && scores.length === 1 &&
        ["SCORE 1 0", "SCORE 0 1"].includes(scores[0]), `incomplete match: ${round}`);
      return scores[0] === "SCORE 1 0";
    }).length;
  }
  try {
    const control = await series(true);
    check(!passes(control), `FIRE 0 1 passed the aim threshold: ${control}/${matches}`);
    const wins = await series(false);
    check(passes(wins), `reference agent won ${wins}/${matches}, expected at least 4`);
    console.log(`[ok] --vs-ai 2 wins: reference ${wins}/${matches}, FIRE 0 1 ${control}/${matches}, --keep-alive and --log passed`);
  } finally {
    fs.rmSync(logDir, { recursive: true, force: true });
  }
}

// Seed 2001 exposed eight identical capped throws. Keep the broader sweep
// so a different wind or skyline cannot bring that stall back unnoticed.
async function testBlockedThrows() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-aim-"));
  let longest = 0, wins = 0;
  try {
    for (let seed = 2001; seed <= 2060; seed++) {
      const file = path.join(dir, seed + ".log");
      const args = ["--seed", String(seed), "--vs-ai", "3", "--log", file];
      await withServer(args, async (_, srv) => {
        await playReference(srv.port);
        for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
        check(srv.proc.exitCode === 0, `seed ${seed} did not exit cleanly`);
      });
      const log = fs.readFileSync(file, "utf8");
      const final = log.match(/^SCORE .*$/gm)?.at(-1);
      check(/^SCORE (3 [012]|[012] 3)$/.test(final), `seed ${seed} incomplete: ${final}`);
      if (final.startsWith("SCORE 3 ")) wins++;
      let last = "", run = 0, round = "";
      for (const line of log.split(/\r?\n/)) {
        if (line.startsWith("ROUND ")) {
          round = line;
          last = "";
        }
        if (!line.startsWith("SHOT 1 ")) continue;
        run = line === last ? run + 1 : 1;
        last = line;
        longest = Math.max(longest, run);
        check(run <= 2, `${round}: ${line} repeated ${run} times`);
      }
    }
    check(longest > 0, "no agent throws recorded");
    console.log(`[ok] reference vs tier 3, seeds 2001 to 2060: ${wins}/60 wins, longest run ${longest}`);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

async function testArenaBench() {
  const run = async (rounds, t1, t2, seed) => {
    const { stdout } = await execFileAsync(NETPLAY, ["--bench", rounds, "--t1", t1, "--t2", t2, "--seed", seed].map(String));
    const pick = (re) => {
      const m = stdout.match(re);
      if (!m) throw new Error(`Arena benchmark output lacks ${re}: ${stdout}`);
      return m.slice(1).map(Number);
    };
    pick(/(BENCHMARK COMPLETE)/);
    const [played, skylines] = pick(/ROUNDS=(\d+)  SKYLINES=(\d+)/);
    const [a] = pick(/A\(T\d\) WINS=(\d+)/);
    const [b] = pick(/B\(T\d\) WINS=(\d+)/);
    const [unfinished] = pick(/UNFINISHED=(\d+)/);
    const [score, lo, hi] = pick(/A SCORE=([\d.]+)%  95% INTERVAL=([\d.]+)% TO ([\d.]+)%/);
    const verdict = stdout.match(/VERDICT: (\S+)/)?.[1];
    if (a + b + unfinished !== played || played !== 2 * skylines) throw new Error(`Rounds do not add up: ${stdout}`);
    // The interval must be the Wilson interval of the score, one skyline per unit
    const z = 1.96;
    const m = (a + unfinished / 2) / played;
    const d = 1 + (z * z) / skylines;
    const mid = (m + (z * z) / (2 * skylines)) / d;
    const half = (z / d) * Math.sqrt((m * (1 - m)) / skylines + (z * z) / (4 * skylines * skylines));
    const want = [m, Math.max(0, mid - half), Math.min(1, mid + half)].map((v) => v * 100);
    if ([score, lo, hi].some((v, i) => Math.abs(v - want[i]) > 0.0501)) throw new Error(`Interval is not ${want}: ${stdout}`);
    const expected = want[1] > 50 ? "A" : want[2] < 50 ? "B" : "too";
    if (verdict !== expected) throw new Error(`Verdict is not ${expected}: ${stdout}`);
    return { played, unfinished, verdict, stdout };
  };
  const jobs = [];
  for (const seed of [7, 4242]) for (const t of [[1, 1], [2, 2], [3, 3]]) jobs.push(run(300, ...t, seed));
  const [small, odd, again, low, high, mirror, ...equal] = await Promise.all([
    run(2, 2, 3, 42424), run(7, 2, 3, 42424), run(7, 2, 3, 42424), run(300, 1, 2, 7), run(300, 2, 3, 7), run(300, 3, 1, 7), ...jobs,
  ]);
  if (small.played !== 2 || odd.played !== 8) throw new Error("An odd round count must complete the last pair");
  if (odd.stdout !== again.stdout) throw new Error("Same seed, different benchmark");
  if (low.verdict !== "B" || high.verdict !== "B" || mirror.verdict !== "A") {
    throw new Error(`Tier order broken:\n${low.stdout}${high.stdout}${mirror.stdout}`);
  }
  // Blocked opponents used to repeat one throw and stall 16% of these rounds
  const stalled = equal.reduce((n, r) => n + r.unfinished, 0);
  const played = equal.reduce((n, r) => n + r.played, 0);
  if (stalled > played * 0.04) throw new Error(`${stalled} of ${played} rounds between equal tiers never ended`);
  console.log(`[ok] arena benchmark: paired seats, interval, tier order; ${stalled} of ${played} even rounds unfinished`);
}

// Runs one server and hands out clients; everything is closed at the end.
async function withServer(args, fn) {
  const srv = await startServer(args);
  const all = [];
  const join = async (first = "", opts = {}) => {
    const c = new LineClient(srv.port);
    all.push(c);
    await c.connect();
    if (first) c.sendRaw(first + "\n");
    if (opts.wait) await c.waitFor((l) => l === opts.wait, `${first} -> ${opts.wait}`);
    return c;
  };
  try {
    await fn(join, srv);
  } finally {
    all.forEach((c) => c.close());
    if (srv.proc.exitCode === null && srv.proc.signalCode === null) srv.proc.kill();
    await waitForExit(srv.proc);
  }
}

async function testLogTrouble() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-log-"));
  try {
    // A log that cannot be opened is reported before anyone connects
    const badPort = await freePort();
    const bad = spawn(NETPLAY, ["--serve", String(badPort), "--log", path.join(dir, "missing", "a.log")], { stdio: ["ignore", "pipe", "pipe"] });
    let out = "";
    bad.stdout.on("data", (d) => (out += d));
    const code = await Promise.race([new Promise((r) => bad.on("exit", r)), sleep(4000).then(() => "still running")]);
    bad.kill();
    await waitForExit(bad);
    check(code === 1 && out.includes("ERROR: cannot write the log file"), `unusable log at start: exit ${code}, ${out}`);

    // A log that fails later is switched off, and the match goes on
    const file = path.join(dir, "b.log");
    await withServer(["--seed", "42", "--log", file], async (join, srv) => {
      const p1 = await join("PLAY", { wait: "SEAT 1" });
      const p2 = await join("PLAY", { wait: "SEAT 2" });
      await p1.waitFor((l) => l === "TURN 1", "first turn");
      check(fs.readFileSync(file, "utf8").startsWith("ROUND 1"), "log starts with the round");
      fs.rmSync(file);
      fs.mkdirSync(file);
      p1.sendRaw("FIRE 5 100\n");
      await p2.waitFor((l) => l === "TURN 2", "match goes on without its log");
      p2.sendRaw("FIRE 5 100\n");
      await p1.waitFor((l) => l === "TURN 1", "and on");
      check(srv.getOut().split("logging is off").length === 2, `one warning: ${srv.getOut()}`);
    });
    console.log("[ok] log: refused at start when unusable, switched off with one warning when it fails later");
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

async function testRateLimitSparesThrows() {
  await withServer(["--seed", "42"], async (join) => {
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    const p2 = await join("PLAY", { wait: "SEAT 2" });
    await p1.waitFor((l) => l === "TURN 1", "first turn");
    // 90 lines cannot fit in two clock seconds' worth of 30
    p1.sendRaw("PING\n".repeat(90) + "FIRE 5 100\n");
    await p2.waitFor((l) => l === "SHOT 1 5 100", "a legal throw survives the rate limit");
    // Replies to one player arrive in order, so its own SHOT line comes last
    await p1.waitFor((l) => l === "SHOT 1 5 100", "the thrower hears of it too");
    check(p1.all.includes("ERR rate limit exceeded"), "control: the limit was reached");
    // Refused throws still count against it
    p1.sendRaw("FIRE 5 100\n".repeat(90));
    await p1.until(() => p1.all.filter((l) => /^ERR (not your turn|rate limit)/.test(l)).length >= 90 + 30, "every line answered");
    check(p1.all.filter((l) => l === "ERR not your turn").length <= 60, "illegal throws are limited");
  });
  console.log("[ok] rate limit: spares a legal throw, still stops a flood");
}

async function testAgentRetries() {
  const got = [];
  const server = net.createServer((s) => {
    let buf = "";
    s.on("error", () => {});
    s.on("data", (d) => {
      buf += d;
      const parts = buf.split("\n");
      buf = parts.pop();
      for (const l of parts) {
        if (l === "RULES") {
          s.write(
            "RULE grid 640 400\nRULE launch 8 14\nRULE box 6 0 16\nRULE splash 16 0 8\n" +
            "RULE physics 200 357.7708763999664 60\nRULE flight 15\nRULE crater 12\n" +
            "RULE wind 60\nRULE winscore 3\nRULE turntimeout 60\nRULE end\n"
          );
          continue;
        }
        if (!l.startsWith("FIRE")) continue;
        got.push(l);
        const [, a, p] = l.split(" ");
        s.write(got.length === 1 ? "ERR rate limit exceeded\n" : `SHOT 1 ${a} ${p}\nIMPACT 640 5 OFF\nTURN 2\nBYE match complete\n`);
      }
    });
    s.write("HELLO qbarrage 1\nSEAT 1\nSEED 7\nROUND 1\nSKY 0 640 90\nSKYEND\nPOS 1 100 90\nPOS 2 540 90\nWIND 0\nSCORE 0 0\nTURN 1\n");
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const ag = spawn(process.execPath, ["tools/example-agent/agent.mjs", "127.0.0.1", String(server.address().port)], { stdio: "ignore" });
  const code = await Promise.race([new Promise((r) => ag.on("exit", r)), sleep(6000).then(() => "still waiting")]);
  ag.kill();
  server.close();
  check(code === 0 && got.length === 2 && got[0] === got[1], `agent repeats a refused throw once: exit ${code}, ${got}`);
  console.log("[ok] reference agent repeats a refused throw");
}

async function testQuickWatcherIsNotSeated() {
  await withServer(["--seat-wait", "0", "--vs-ai", "1"], async (join) => {
    const w = await join("");
    await sleep(60);
    w.sendRaw("WATCH\n");
    await w.waitFor((l) => l === "SPEC", "a watcher gets time to say so with --seat-wait 0");
    const silent = await join("");
    await silent.waitFor((l) => l === "SEAT 1", "silence still means PLAY");
  });
  console.log("[ok] --seat-wait 0 leaves a watcher time to answer");
}

async function testFullHouse() {
  await withServer(["--seat-wait", "30"], async (join) => {
    for (let i = 0; i < 6; i++) await join("WATCH", { wait: "SPEC" });
    await join("PLAY", { wait: "SEAT 1" });
    await join("PLAY", { wait: "SEAT 2" });
    // Real clients speak first; unread input must not cost them the answer
    await Promise.all(Array.from({ length: 12 }, async () => {
      const ninth = await join("PLAY");
      await ninth.until(() => ninth.closed, "ninth connection closed");
      check(ninth.all.join("|") === "HELLO qbarrage 1|BYE server is full", `ninth is told why: ${ninth.all}`);
    }));
  });
  console.log("[ok] a ninth connection hears that the server is full");
}

// Straight up at power 1 comes down on the thrower's own rooftop.
const SELF_HIT = "FIRE 90 1\n";

async function testKeepAliveQueue() {
  let inconclusive = 0;
  for (let round = 0; ; round++) {
    let verdict = "";
    await withServer(["--vs-ai", "1", "--win-score", "1", "--keep-alive", "--seat-wait", "60", "--seed", "42"], async (join) => {
      const p = await join("PLAY", { wait: "SEAT 1" });
      const next = await join("");
      await next.waitFor((l) => l === "HELLO qbarrage 1", "next player connected");
      await p.waitFor((l) => l === "TURN 1", "first match");
      p.sendRaw(SELF_HIT);
      next.sendRaw("PLAY\n");
      await p.waitFor((l) => l === "BYE match complete", "first match ends");
      await next.until(() => next.closed || next.all.includes("TURN 1"), "next player hears something");
      verdict = !next.all.includes("TURN 1") ? "dropped" : next.all.includes("SPEC") ? "early" : "played";
      check(verdict !== "dropped", `a PLAY sent as a match ends must not be dropped: ${next.all}`);
    });
    // PLAY read just before the throw joins the running match as a watcher
    if (verdict === "played" && round >= 2) break;
    if (verdict === "early" && ++inconclusive > 8) throw new Error("the end of the match was never hit");
  }
  console.log("[ok] keep-alive: a PLAY sent as a match ends counts for the next one");
}

async function testMatchEndGoodbyes() {
  // Without --keep-alive an undecided connection still gets its goodbye
  await withServer(["--vs-ai", "1", "--win-score", "1", "--seat-wait", "60", "--seed", "42"], async (join, srv) => {
    const p = await join("PLAY", { wait: "SEAT 1" });
    const idle = await join("");
    await p.waitFor((l) => l === "TURN 1", "match");
    await idle.waitFor((l) => l === "HELLO qbarrage 1", "undecided connection");
    p.sendRaw(SELF_HIT);
    await p.waitFor((l) => l.startsWith("SHOT"), "the last throw");
    idle.sendRaw("PLAY\n");
    await idle.until(() => idle.closed, "server lets go");
    check(idle.all.at(-1) === "BYE match complete", `goodbye arrives: ${idle.all}`);
    await idle.until(() => srv.proc.exitCode === 0, "server exits cleanly");
  });
  console.log("[ok] match end: an undecided connection still gets its goodbye");
}

async function testMatchEndWatcher() {
  // A watcher who decides while a match ends is not seated by the next one
  await withServer(["--vs-ai", "1", "--win-score", "1", "--keep-alive", "--seat-wait", "0", "--seed", "42"], async (join) => {
    const p = await join("PLAY", { wait: "SEAT 1" });
    await p.waitFor((l) => l === "TURN 1", "match");
    const w = await join("");
    await w.waitFor((l) => l === "HELLO qbarrage 1", "watcher connects");
    p.sendRaw(SELF_HIT);
    await p.waitFor((l) => l.startsWith("SHOT"), "the last throw");
    w.sendRaw("WATCH\n");
    await w.waitFor((l) => l === "SPEC", "watcher stays a watcher");
    check(!w.all.some((l) => l.startsWith("SEAT")), `no seat for a watcher: ${w.all}`);
  });
  console.log("[ok] match end: a watcher who decides just then is not seated");
}

async function testNameLeavesWithPlayer() {
  await withServer(["--win-score", "1", "--seed", "42"], async (join) => {
    const ann = await join("NAME Ann", { wait: "INFO P1 IS Ann" });
    ann.sendRaw("QUIT\n");
    await ann.until(() => ann.closed, "Ann leaves before the match");
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    const p2 = await join("PLAY", { wait: "SEAT 2" });
    await p1.waitFor((l) => l === "TURN 1", "first turn");
    p1.sendRaw("FIRE 5 100\n");
    await p2.waitFor((l) => l === "TURN 2", "second turn");
    p2.sendRaw(SELF_HIT);
    const won = await p1.waitFor((l) => l.startsWith("INFO MATCH WINNER"), "a winner");
    check(won === "INFO MATCH WINNER PLAYER 1 (SYSOP-1)", `the seat forgets Ann: ${won}`);
  });
  console.log("[ok] a player's name leaves with the player");
}

async function testLongBurst() {
  await withServer(["--seat-wait", "30"], async (join) => {
    const c = await join("PLAY", { wait: "SEAT 1" });
    c.sendRaw(("x".repeat(3000) + "\n").repeat(6) + "PING\n");
    await c.waitFor((l) => l === "PONG", "the end of an 18 KB burst is still read");
    check(c.all.filter((l) => l === "ERR line exceeds 120 bytes").length === 6, "each long line is answered once");
  });
  console.log("[ok] a burst larger than one read loses nothing");
}

async function testWebPageIsNotAPlayer() {
  await withServer(["--seat-wait", "30"], async (join) => {
    const web = await join("");
    web.sendRaw("POST / HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: text/plain\r\n\r\n\nPLAY\nSAY hello from a page\n");
    await web.until(() => web.closed, "a web request is closed");
    check(web.all.includes("BYE this is not a web server") && !web.all.some((l) => l.startsWith("SEAT")), `no seat for a web page: ${web.all}`);
    const long = await join("");
    long.sendRaw("POST /" + "a".repeat(200) + " HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n\nPLAY\nSAY hello from a page\n");
    await long.until(() => long.closed, "a long web address is closed too");
    check(!long.all.some((l) => l.startsWith("SEAT")), `no seat for a long address: ${long.all}`);
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    check(!p1.all.some((l) => l.startsWith("SAY")), "nothing it said is kept");
  });
  console.log("[ok] a web page cannot take a seat through the browser");
}

async function testFloodIsClosed() {
  await withServer(["--seat-wait", "30"], async (join) => {
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    const f = await join("");
    f.sendRaw("\n".repeat(20000));
    await f.until(() => f.closed, "a flood is closed");
    check(f.all.filter((l) => l.startsWith("ERR")).length <= 900, "and not answered line by line");
    p1.sendRaw("PING\n");
    await p1.waitFor((l) => l === "PONG", "the other player is still served");
  });
  console.log("[ok] a flood of lines closes that connection only");
}

async function testAbsentPlayers() {
  await withServer(["--turn-timeout", "1", "--keep-alive"], async (join) => {
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    const p2 = await join("PLAY", { wait: "SEAT 2" });
    await p1.waitFor((l) => l === "BYE player 1 is away", "three forfeits end the match", 15000);
    await p2.until(() => p2.closed, "both seats are freed");
    check(p2.all.filter((l) => l === "INFO P1 FORFEITED TURN (TIMEOUT)").length === 3, "after exactly three");
    await join("PLAY", { wait: "SEAT 1" });
  });
  await withServer(["--lobby-wait", "1", "--seat-wait", "2"], async (join) => {
    const quiet = await join("");
    const seated = await quiet.waitFor((l) => l === "SEAT 1", "silence takes a seat").then(() => Date.now());
    await quiet.waitFor((l) => l.startsWith("BYE nobody came"), "and is let go later");
    check(Date.now() - seated > 700, "the wait starts with the seat, not the connection");
    const p = await join("PLAY", { wait: "SEAT 1" });
    await p.waitFor((l) => l.startsWith("BYE nobody came"), "a seat is not kept forever");
    await join("PLAY", { wait: "SEAT 1" });
  });
  console.log("[ok] absent players: three forfeits end a match, an endless wait frees the seat");
}

async function testTurnGap() {
  let ready = 0;
  const trace = timingTrace(() => ready++);
  trace(Buffer.from("SPEC\r\nPO"), 3);
  trace(Buffer.from("NG\nTURN 1\nSHOT 1 30 40\r"), 4);
  trace(Buffer.from("\nIMPACT 1 2 SKY\nTU"), 5);
  trace(Buffer.from("RN 2\nSHOT 2 30 40\nIMPACT 1 2 PLAYER 1\nSCORE 0 1\n"), 30);
  trace(Buffer.from("ROUND 2\nTURN 2\nSHOT 2 30 40\nIMPACT 1 2 PLAYER 1\n"), 40);
  const report = trace(Buffer.from("SCORE 0 2\nBYE match complete\n"), 42);
  assert.equal(ready, 1);
  assert.equal(report.pingMs, 4);
  assert.deepEqual(report.throws.map((t) => [t.end, t.gapMs]), [["turn", 25], ["round", 10], ["match", 2]]);
  assert.throws(() => timingTrace()(Buffer.from("SHOT 1 30 40\n"), 0), /unexpected/);
  assert.throws(() => timingTrace()(Buffer.from("SPEC\nSHOT 1 30 40\nTURN 2\n"), 0), /IMPACT/);
  assert.throws(() => timingTrace()(Buffer.from("BYE server is full\n"), 0), /incomplete/);
  assert.throws(() => timingTrace()(Buffer.alloc(122), 0), /oversized/);
  assert.throws(() => timingTrace()(Buffer.from("x".repeat(121) + "\n"), 0), /oversized/);
  const coalesced = timingTrace()(Buffer.from(
    "SPEC\nPONG\nSHOT 1 30 40\nIMPACT 1 2 PLAYER 2\nSCORE 3 0\nBYE match complete\n"), 10);
  assert.equal(coalesced.throws[0].gapMs, 0);
  assert.equal(coalesced.events, 1);
  await assert.rejects(execFileAsync(process.execPath, ["test/turn_gap.mjs", "localhost", "65536"]),
    (error) => error.code === 2 && error.stderr.includes("Usage"));
  assert.throws(() => timingTrace()(Buffer.alloc(1024 * 1024 + 1), 0), /exceeds/);
  await withServer(["--vs-ai", "2", "--seed", "4242"], async (_join, srv) => {
    const ready = Promise.withResolvers();
    const [live] = await Promise.all([
      watchTiming("127.0.0.1", srv.port, ready.resolve),
      ready.promise.then(() => playReference(srv.port)),
    ]);
    assert.equal(live.throws.at(-1).end, "match");
    assert.ok(live.throws.some((t) => t.end === "round"));
    assert.ok(live.throws.every((t) => t.gapMs >= 0 && t.shotEvent <= t.endEvent));
    const stats = checkCoalescedTrace(live, { maxOverhead: 4 });
    assert.equal(stats.splitThrows, 0);
    console.log("[ok] loopback spectator timing", JSON.stringify({ ...live, coalescing: stats }));
  });
}

// Local TCP proxy that intentionally fragments every server->client write into
// fixed chunkSize-byte segments, proving clients still parse coalesced server
// writes cleanly under arbitrary TCP byte-stream segmentation.
async function withChunkingProxy(targetPort, chunkSize, fn) {
  const openSockets = new Set();
  const proxyPort = await freePort();
  const proxy = net.createServer((clientSock) => {
    openSockets.add(clientSock);
    const upstream = net.createConnection({ host: "127.0.0.1", port: targetPort });
    openSockets.add(upstream);
    clientSock.setNoDelay(true);
    upstream.on("data", (buf) => {
      for (let off = 0; off < buf.length; off += chunkSize) {
        if (!clientSock.destroyed) clientSock.write(buf.subarray(off, off + chunkSize));
      }
    });
    clientSock.on("data", (buf) => {
      if (!upstream.destroyed) upstream.write(buf);
    });
    const endBoth = () => {
      if (!clientSock.destroyed) clientSock.end();
      if (!upstream.destroyed) upstream.end();
    };
    upstream.on("end", () => { if (!clientSock.destroyed) clientSock.end(); });
    clientSock.on("end", () => { if (!upstream.destroyed) upstream.end(); });
    upstream.on("error", endBoth);
    clientSock.on("error", endBoth);
    clientSock.on("close", () => openSockets.delete(clientSock));
    upstream.on("close", () => openSockets.delete(upstream));
  });
  await new Promise((resolve, reject) => {
    proxy.once("error", reject);
    proxy.listen(proxyPort, "127.0.0.1", resolve);
  });
  try {
    return await fn(proxyPort);
  } finally {
    for (const s of openSockets) s.destroy();
    await new Promise((resolve) => proxy.close(resolve));
  }
}

async function testTickCoalescingAndFraming() {
  // 1. Planted negative controls on checkCoalescedTrace (fail closed on splits and multi-segment bloat).
  {
    const trSplit = timingTrace();
    trSplit(Buffer.from("SPEC\nPONG\n"), 1);
    trSplit(Buffer.from("SHOT 1 45 55\n"), 2);
    const repSplit = trSplit(Buffer.from("IMPACT 100 50 PLAYER 2\nCRATER 100 50 12\nSCORE 1 0\nBYE match complete\n"), 205);
    assert.throws(() => checkCoalescedTrace(repSplit), /split across TCP data events \(2 -> 3/);

    const trUnbatched = timingTrace();
    const perLineRecords = [
      "HELLO qbarrage 1\n", "INFO PLAY\n", "SPEC\n", "PONG\n",
      "SEED 4242\n", "ROUND 1\n", "SKY 0 64 80\n", "SKYEND\n", "POS 1 32 80\n", "POS 2 600 80\n", "WIND 0\n", "SCORE 0 0\n", "TURN 1\n",
      "SHOT 1 45 55\n", "IMPACT 300 80 SKY\n", "CRATER 300 80 12\n", "TURN 2\n",
      "SHOT 2 45 55\n", "IMPACT 32 80 PLAYER 1\n", "CRATER 32 80 12\n", "SCORE 0 1\n", "BYE match complete\n",
    ];
    let repUnbatched = null;
    for (let i = 0; i < perLineRecords.length; i++) {
      repUnbatched = trUnbatched(Buffer.from(perLineRecords[i]), i);
    }
    assert.throws(() => checkCoalescedTrace(repUnbatched), /split across TCP data events/);

    const trBloated = timingTrace();
    for (let i = 0; i < 6; i++) trBloated(Buffer.from(`INFO tick ${i}\n`), i);
    trBloated(Buffer.from("SPEC\nPONG\n"), 7);
    const repBloated = trBloated(Buffer.from("SHOT 1 45 55\nIMPACT 32 80 PLAYER 2\nSCORE 1 0\nBYE match complete\n"), 8);
    assert.throws(() => checkCoalescedTrace(repBloated, { maxOverhead: 4 }), /at most one TCP data event per tick/);
  }

  // 2. 2P duel (P1 vs P2) + spectator + late-joining spectator + RULES/MAP bursts:
  //    every burst, throw, late-join snapshot, and QUIT goodbye coalesces into one TCP data event.
  await withServer(["--seed", "4242", "--win-score", "3"], async (join) => {
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    const p2 = await join("PLAY", { wait: "SEAT 2" });
    const spec = await join("WATCH", { wait: "SPEC" });
    await Promise.all([
      p1.waitFor((l) => l === "TURN 1", "2p p1 TURN 1"),
      p2.waitFor((l) => l === "TURN 1", "2p p2 TURN 1"),
      spec.waitFor((l) => l === "TURN 1", "2p spec TURN 1"),
    ]);

    // RULES (11 lines ending with RULE end) must arrive in one TCP data event.
    const rulesFrom = p1.chunks.length;
    p1.sendRaw("RULES\n");
    await p1.waitFor((l) => l === "RULE end", "2p RULES end");
    const rulesChunks = p1.chunks.slice(rulesFrom).filter((c) => c.lines.some((l) => l.startsWith("RULE ")));
    assert.equal(rulesChunks.length, 1, `RULES split across ${rulesChunks.length} TCP data events`);
    assert.equal(rulesChunks[0].lines.filter((l) => l.startsWith("RULE ")).length, 11);

    // MAP (18 INFO lines) must arrive in one TCP data event.
    const mapFrom = p1.chunks.length;
    p1.sendRaw("MAP\n");
    await p1.waitFor((l) => l === "INFO ================================================================", "2p MAP end");
    const mapChunks = p1.chunks.slice(mapFrom).filter((c) => c.lines.some((l) => l.startsWith("INFO ")));
    assert.equal(mapChunks.length, 1, `MAP split across ${mapChunks.length} TCP data events`);
    assert.equal(mapChunks[0].lines.filter((l) => l.startsWith("INFO ")).length, 18);

    // Active throw: SHOT + IMPACT + CRATER + TURN arrive in one TCP data event on P1, P2, and spectator.
    const marks = [p1.chunks.length, p2.chunks.length, spec.chunks.length];
    p1.sendRaw("FIRE 45 55\n");
    await Promise.all([
      p1.waitFor((l) => l === "TURN 2", "2p p1 TURN 2"),
      p2.waitFor((l) => l === "TURN 2", "2p p2 TURN 2"),
      spec.waitFor((l) => l === "TURN 2", "2p spec TURN 2"),
    ]);
    for (const [label, client, from] of [["P1", p1, marks[0]], ["P2", p2, marks[1]], ["SPEC", spec, marks[2]]]) {
      const throwChunks = client.chunks.slice(from).filter((c) =>
        c.lines.some((l) => l.startsWith("SHOT ") || l.startsWith("IMPACT ") || l.startsWith("TURN "))
      );
      assert.equal(throwChunks.length, 1, `${label} throw split across ${throwChunks.length} chunks: ${JSON.stringify(throwChunks)}`);
      const ls = throwChunks[0].lines;
      const iShot = ls.indexOf("SHOT 1 45 55");
      const iImp = ls.findIndex((l) => l.startsWith("IMPACT "));
      const iTurn = ls.indexOf("TURN 2");
      assert.ok(iShot >= 0 && iImp === iShot + 1 && iTurn > iImp, `${label} unexpected throw order: ${JSON.stringify(ls)}`);
    }

    // Late-joining spectator after a crater exists receives SPEC + full snapshot (with CRATER) in one data event.
    const late = await join("");
    await late.waitFor((l) => l === "HELLO qbarrage 1", "late spec HELLO");
    const lateFrom = late.chunks.length;
    late.sendRaw("WATCH\n");
    await late.waitFor((l) => l === "TURN 2", "late spec TURN 2");
    const snapChunks = late.chunks.slice(lateFrom).filter((c) =>
      c.lines.some((l) => l === "SPEC" || l.startsWith("SEED ") || l === "TURN 2")
    );
    assert.equal(snapChunks.length, 1, `late spectator snapshot split across ${snapChunks.length} chunks`);
    assert.ok(snapChunks[0].lines.includes("SPEC") && snapChunks[0].lines.includes("SKYEND") && snapChunks[0].lines.includes("TURN 2"));

    // Clean QUIT flushes BYE goodbye to P1 and BYE player 1 quit to P2 + spectators.
    p1.sendRaw("QUIT\n");
    await Promise.all([
      p1.waitFor((l) => l === "BYE goodbye", "p1 BYE goodbye"),
      p2.waitFor((l) => l === "BYE player 1 quit", "p2 BYE quit"),
      spec.waitFor((l) => l === "BYE player 1 quit", "spec BYE quit"),
      late.waitFor((l) => l === "BYE player 1 quit", "late BYE quit"),
    ]);
  });

  // 3. Paired TCP arena (--arena 2 --vs-ai 2 --seed 7): 0 split throws across all 4 rounds,
  //    leg transitions, and final RESULT arena + RESULT verdict + BYE match complete.
  let arenaStats = null;
  await withServer(["--arena", "2", "--vs-ai", "2", "--seed", "7"], async (join, srv) => {
    const ready = Promise.withResolvers();
    const specRaw = await join("WATCH", { wait: "SPEC" });
    const [live] = await Promise.all([
      watchTiming("127.0.0.1", srv.port, ready.resolve),
      ready.promise.then(() =>
        execFileAsync(process.execPath, ["tools/example-agent/agent.mjs", "127.0.0.1", String(srv.port), "COALESCE-ARENA"], { timeout: 20000 })
      ),
    ]);
    await specRaw.waitFor((l) => l === "BYE match complete", "arena spec BYE", 10000);
    for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
    assert.equal(srv.proc.exitCode, 0);
    arenaStats = checkCoalescedTrace(live, { maxOverhead: 4 });
    const finalChunk = specRaw.chunks.find((c) => c.lines.includes("BYE match complete"));
    assert.ok(finalChunk, "missing final chunk with BYE match complete");
    assert.ok(
      finalChunk.lines.some((l) => l.startsWith("SHOT ")) &&
      finalChunk.lines.some((l) => l.startsWith("RESULT arena ")) &&
      finalChunk.lines.some((l) => l.startsWith("RESULT verdict ")),
      `arena final tick was split: ${JSON.stringify(finalChunk.lines)}`
    );
  });

  // 4. Fragmented client reads (1-byte and 3-byte TCP chunking proxy) against coalesced server:
  //    both tools/example-agent/agent.mjs and built-in NETPLAY --bot complete with zero protocol errors.
  for (const [chunkSize, label, useBot] of [
    [1, "1-byte proxy + agent.mjs", false],
    [3, "3-byte proxy + netplay --bot", true],
  ]) {
    await withServer(["--vs-ai", "2", "--seed", "4242"], async (_join, srv) => {
      await withChunkingProxy(srv.port, chunkSize, async (proxyPort) => {
        if (!useBot) {
          const { stdout } = await execFileAsync(
            process.execPath,
            ["tools/example-agent/agent.mjs", "127.0.0.1", String(proxyPort), "FRAG-AGENT"],
            { timeout: 25000 }
          );
          check(stdout.includes("server closed: BYE match complete"), `${label} did not finish: ${stdout}`);
        } else {
          const { stdout } = await execFileAsync(
            NETPLAY,
            ["--bot", `127.0.0.1:${proxyPort}`, "--tier", "2"],
            { timeout: 25000 }
          );
          check(stdout.includes("BYE match complete") || stdout.includes("match complete"), `${label} did not finish: ${stdout}`);
        }
      });
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0, `${label} server exit ${srv.proc.exitCode}`);
    });
  }

  // 5. Slow-reader / stalled spectator + bounded outbox burst (20 MAPs in one burst):
  //    a paused spectator never stalls the match, healthy spectator still sees 0 split throws,
  //    and all 20 MAP replies (360 INFO lines) arrive complete and in exact order.
  let slowReaderStats = null;
  await withServer(["--vs-ai", "2", "--seed", "4242"], async (join, srv) => {
    const stalled = await join("WATCH", { wait: "SPEC" });
    stalled.sock.pause(); // stop draining TCP receive buffer for the rest of the match

    const burster = await join("WATCH", { wait: "SPEC" });
    const ready = Promise.withResolvers();
    const watchPromise = watchTiming("127.0.0.1", srv.port, ready.resolve);
    await ready.promise;

    const agentPromise = playReference(srv.port);
    await burster.waitFor((l) => l === "TURN 1", "burster TURN 1");
    // Send 20 MAP commands in one burst (~25 KiB of INFO lines in one tick, under 30/s rate limit).
    burster.sendRaw("MAP\n".repeat(20));

    const [live] = await Promise.all([watchPromise, agentPromise]);
    await burster.waitFor((l) => l === "BYE match complete", "burster BYE", 10000);
    stalled.close();
    for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
    assert.equal(srv.proc.exitCode, 0);

    slowReaderStats = checkCoalescedTrace(live, { maxOverhead: 4 });
    const mapHeaders = burster.all.filter((l) => l.includes("QBARRAGE SKYLINE")).length;
    const mapFooters = burster.all.filter((l) => l === "INFO ================================================================").length;
    assert.equal(mapHeaders, 20, `expected 20 complete MAP headers under burst, got ${mapHeaders}`);
    assert.equal(mapFooters, 20, `expected 20 complete MAP footers under burst, got ${mapFooters}`);
  });

  console.log(
    `[ok] tick coalescing & framing: 3/3 planted negative controls caught, 2P+RULES+MAP+late-spec 1-event coalescing, ` +
    `arena (${arenaStats.events} events / ${arenaStats.throwCount} throws, 0 splits), ` +
    `1B/3B fragmented client proxies OK, slow-reader + 20-MAP burst OK (${slowReaderStats.events} events / ${slowReaderStats.throwCount} throws, 0 splits)`
  );
}

function verifyGridAgainstRules(rules, grid) {
  const sky = new Uint8Array(rules.w * rules.h);
  const pos = { 1: { x: 0, y: 0 }, 2: { x: 0, y: 0 } };
  let wind = 0;
  for (const line of grid.snapshot) {
    const parts = line.split(" ");
    if (parts[0] === "SKY") {
      const [bx, bw, bh] = parts.slice(1).map(Number);
      for (let x = bx; x < bx + bw; x++) {
        for (let y = 0; y < bh; y++) sky[y * rules.w + x] = 1;
      }
    } else if (parts[0] === "POS") {
      pos[Number(parts[1])] = { x: Number(parts[2]), y: Number(parts[3]) };
    } else if (parts[0] === "WIND") {
      wind = Number(parts[1]);
    }
  }
  const seat = grid.seat ?? 1;
  const opp = 3 - seat;
  const oppTag = `PLAYER ${opp}`;
  const selfTag = `PLAYER ${seat}`;
  for (let a = 0; a <= 90; a++) {
    for (let p = 1; p <= 100; p++) {
      const impact = simThrowFromRules(rules, sky, pos, wind, seat, a, p);
      const [, xs, ys, what] = impact.match(/^IMPACT (-?\d+) (-?\d+) (.+)$/);
      const x = Number(xs), y = Number(ys);
      let expected;
      if (what === oppTag) {
        const direct =
          x >= pos[opp].x - rules.boxHalfW && x <= pos[opp].x + rules.boxHalfW &&
          y >= pos[opp].y + rules.boxYMin && y <= pos[opp].y + rules.boxYMax;
        expected = direct ? "D" : "S";
      } else if (what === selfTag) {
        expected = "X";
      } else if (what === "SKY") {
        expected = "#";
      } else {
        expected = ".";
      }
      assert.equal(
        grid.rows[a][p],
        expected,
        `seed ${grid.seed} seat ${seat} (${a},${p}): BASIC=${grid.rows[a][p]} vs RULES=${expected} (${impact})`
      );
    }
  }
}

// Cross-check published cards with untouched starts, then play their answers.
// Each shot has a separate server so a previous crater cannot affect it.
async function testPuzzles() {
  // 1. Planted negative controls on 4-connected region & square-tolerance math.
  {
    const blank = () => Array.from({ length: 91 }, () => Array(100).fill("#"));
    const toRows = (g) => g.map((r) => r.join(""));

    // Diagonal-only wins must remain 2 disconnected regions, never 1.
    const diag = blank();
    diag[10][9] = "D"; diag[11][10] = "S";
    const rDiag = analyzeGrid(toRows(diag));
    assert.deepEqual(rDiag.sizes, [1, 1]);
    assert.equal(rDiag.largest, 1);

    // Single isolated win cannot be reported as forgiving (square side = 1).
    const single = blank();
    single[40][50] = "D";
    const rSingle = analyzeGrid(toRows(single));
    assert.deepEqual(rSingle.sizes, [1]);
    assert.equal(rSingle.largest, 1);
    assert.deepEqual(rSingle.squareOrigin, [40, 51]);

    // A 5x5 all-winning block guarantees +/-2 tolerance around center (22, 52);
    // punching 1 interior hole drops largest square strictly below 5.
    const sq5 = blank();
    for (let a = 20; a <= 24; a++) for (let p = 50; p <= 54; p++) sq5[a][p - 1] = "D";
    const rSq5 = analyzeGrid(toRows(sq5));
    assert.equal(rSq5.largest, 5);
    assert.deepEqual(rSq5.sizes, [25]);
    assert.deepEqual(rSq5.squareOrigin, [20, 50]);
    sq5[22][51] = "#";
    const rHoled = analyzeGrid(toRows(sq5));
    assert.equal(rHoled.largest, 2);
    assert.deepEqual(rHoled.sizes, [24]);
  }

  const docs = name => fs.readFileSync(new URL("../docs/" + name, import.meta.url), "utf8");
  const cards = name => docs(name).split(/\r?\n/).filter(s => /^\| \d+ /.test(s))
    .map(s => s.slice(2, -2).split(" | "));
  const questions = cards("puzzles.md"), answers = cards("puzzle-key.md");
  const roofs = docs("puzzle-roofs.txt").trim().split(/\r?\n/).slice(1);
  assert.equal(roofs.length, 32);
  assert.equal(questions.length, 10);
  assert.equal(answers.length, 10);
  assert.equal(new Set(questions.map(q => q[1])).size, 10);
  for (const args of [
    ["--puzzle"], ["--puzzle", "0"], ["--puzzle", "-1", "50"], ["--puzzle", "91", "1"],
    ["--puzzle", "0", "0"], ["--puzzle", "90", "101"], ["--puzzle", "1a", "2"],
    ["--puzzle", "45", "90", "--seat"], ["--puzzle", "45", "90", "--seat", "0"],
    ["--puzzle", "45", "90", "--seat", "3"], ["--puzzle", "45", "90", "--seat", "x"],
  ]) {
    assert.throws(() => execFileSync(NETPLAY, args, { stdio: "ignore" }), { status: 2 });
  }
  const grids = new Map();
  const start = Date.now();
  for (let seed = 1001; seed <= 1032; seed++) {
    const grid = opening(NETPLAY, seed);
    const strip = grid.snapshot.filter(s => s.startsWith("SKY ")).map(s => s.split(" ").slice(2).join("/"));
    assert.equal(roofs[seed - 1001], seed + "  " + strip.join(" "));
    grids.set(seed, grid);
  }
  const all = [...grids.values()];
  assert.equal(all.filter(g => g.wins.length).length, 25);
  assert.equal(Math.max(...all.map(g => g.largest)), 4);
  assert.deepEqual(all.slice(5, 15).map(g => g.wins.length), [38, 0, 20, 0, 0, 7, 184, 3, 0, 155]);
  // Zero-win skyline check (seed 1007 has 0 winning opening throws).
  assert.equal(grids.get(1007).wins.length, 0);
  assert.equal(grids.get(1007).largest, 0);
  assert.equal(grids.get(1007).sizes.length, 0);
  console.log("[ok] 32 fresh opening grids, 291200 throws + BASIC REGIONS/SQUARE/COUNTS/EXPLAIN in " + (Date.now() - start) + " ms");

  // 2. Independent RULES-driven closed-form solver cross-verification across all 10 cards (91,000 throws)
  //    + seat 2 (9,100 throws) + fail-closed planted 1-cell corruption control.
  let rules = null;
  await withServer(["--seed", "1001", "--vs-ai", "1"], async (join) => {
    const spec = await join("WATCH", { wait: "SPEC" });
    spec.sendRaw("RULES\n");
    await spec.waitFor(s => s === "RULE end", "puzzle RULES");
    rules = parseRulesLines(spec.all);
  });
  const verifyStart = Date.now();
  const cardRoofStrips = new Set();
  let wideCount = 0, narrowCount = 0, splitCount = 0;
  for (const q of questions) {
    const grid = grids.get(Number(q[1]));
    cardRoofStrips.add(grid.snapshot.filter(s => s.startsWith("SKY ")).join("|"));
    verifyGridAgainstRules(rules, grid);
    if (grid.largest >= 4) wideCount++;
    if (grid.wins.length === 1) {
      narrowCount++;
      const [wa, wp] = grid.wins[0];
      for (const [da, dp] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
        const na = wa + da, np = wp + dp;
        if (na >= 0 && na <= 90 && np >= 1 && np <= 100) {
          assert.ok(!"DS".includes(grid.rows[na][np]), `narrow card ${grid.seed} has winning neighbor (${na},${np})`);
        }
      }
    }
    if (grid.sizes.length >= 2) splitCount++;
  }
  assert.equal(cardRoofStrips.size, 10, "curated puzzle cards must have 10 distinct skylines");
  assert.ok(wideCount >= 2 && narrowCount >= 2 && splitCount >= 2, `class counts too small: wide=${wideCount} narrow=${narrowCount} split=${splitCount}`);

  // Seat 2 full 9,100-throw verification on seed 1001.
  const seat2Grid = opening(NETPLAY, 1001, 45, 90, 2);
  assert.deepEqual(seat2Grid.snapshot, grids.get(1001).snapshot);
  verifyGridAgainstRules(rules, seat2Grid);

  // Fail-closed control: flipping 1 of 9,100 cells must throw in verifyGridAgainstRules.
  const corrupted = { ...seat2Grid, rows: seat2Grid.rows.slice() };
  const orig = corrupted.rows[45][90];
  corrupted.rows[45] = corrupted.rows[45].slice(0, 90) + (orig === "D" ? "#" : "D") + corrupted.rows[45].slice(91);
  assert.throws(() => verifyGridAgainstRules(rules, corrupted), /BASIC=.*vs RULES=/);

  // Verify EXPLAIN covers all 5 outcomes (D, S, X, #, .).
  assert.ok(opening(NETPLAY, 1001, 12, 98).explain.startsWith("direct hit on P2 "));
  assert.ok(opening(NETPLAY, 1005, 56, 97).explain.includes("splash hit on P2 ") && opening(NETPLAY, 1005, 56, 97).explain.includes("r2=202"));
  assert.ok(opening(NETPLAY, 1005, 90, 1).explain.startsWith("self-hit on P1 "));
  assert.ok(opening(NETPLAY, 1023, 63, 77).explain.startsWith("hit building "));
  assert.ok(opening(NETPLAY, 1003, 45, 90).explain.startsWith("flew "));
  console.log(`[ok] 100100 throws (10 cards + seat 2) bit-exact vs RULES solver in ${Date.now() - verifyStart} ms; classes wide=${wideCount} narrow=${narrowCount} split=${splitCount}; planted controls caught`);

  async function replay(grid, a, p, expected) {
    assert.equal(grid.rows[a][p], expected);
    await withServer(["--seed", String(grid.seed), "--vs-ai", "1", "--win-score", "1"], async join => {
      const client = await join("PLAY", { wait: "SEAT 1" });
      await client.waitFor(s => s === "TURN 1", "first throw");
      const snapshot = client.all.filter(s => /^(SEED|SKY|POS|WIND) /.test(s));
      assert.deepEqual(snapshot, grid.snapshot);
      client.sendRaw("FIRE " + a + " " + p + "\n");
      const impact = await client.waitFor(s => s.startsWith("IMPACT "), "puzzle impact");
      const [, x, y, what] = impact.match(/^IMPACT (-?\d+) (-?\d+) (.+)$/);
      const [, , px, py] = snapshot.find(s => s.startsWith("POS 2 ")).split(" ").map(Number);
      const direct = Math.abs(x - px) <= 6 && +y >= py && +y <= py + 16;
      const labels = { "PLAYER 1": "X", "PLAYER 2": direct ? "D" : "S", OFF: ".", SKY: "#" };
      assert.equal(labels[what], expected, [grid.seed, a, p, impact].join(" "));
      if (expected === "S") assert.equal((x - px) ** 2 + (y - py - 8) ** 2, grid.seed === 1005 ? 202 : 225);
      if ("DSX".includes(expected)) {
        const score = await client.waitFor(s => s.startsWith("SCORE ") && s !== "SCORE 0 0", "puzzle score");
        assert.equal(score, expected === "X" ? "SCORE 0 1" : "SCORE 1 0");
      }
    });
  }

  for (const [i, q] of questions.entries()) {
    const [id, seed, count, regions, square, good, hit, bad, miss] = answers[i];
    const grid = grids.get(Number(seed));
    const [, left, right, wind] = grid.snapshot.slice(-4);
    const pos = s => s.split(" ").slice(2).join(",");
    assert.deepEqual(q, [String(i + 1), seed, wind.slice(5), pos(left), pos(right)]);
    assert.deepEqual([id, count, regions, square, good], [q[0], String(grid.wins.length),
      grid.sizes.join("+"), String(grid.largest), grid.nearest.join(" ")]);
    const [a, p] = grid.nearest, [b, k] = bad.split(" ").map(Number);
    assert.equal(Math.abs(a - b) + Math.abs(p - k), 1);
    assert.ok("DS".includes(hit) && "#.".includes(miss));
    await replay(grid, a, p, hit);
    await replay(grid, b, k, miss);
  }
  for (let a = 11; a <= 13; a++) for (let p = 97; p <= 99; p++) {
    assert.ok("DS".includes(grids.get(1001).rows[a][p]));
  }
  await replay(grids.get(1001), 12, 98, "D");
  await replay(grids.get(1001), 13, 92, "S");
  await replay(grids.get(1005), 90, 1, "X");
  console.log("[ok] ten answers, neighboring misses, wide center, edge splash and self-hit on fresh servers");
}

// Constants-free throw simulator built solely from a server's RULES reply
// and the closed-form ballistics + 4-connected DDA walk in docs/math.md.
function parseRulesLines(lines) {
  const r = {};
  for (const line of lines) {
    const parts = line.split(" ");
    if (parts[0] !== "RULE") continue;
    const key = parts[1];
    const nums = parts.slice(2).map(Number);
    if (key === "grid") { r.w = nums[0]; r.h = nums[1]; }
    else if (key === "launch") { r.launchDx = nums[0]; r.launchDy = nums[1]; }
    else if (key === "box") { r.boxHalfW = nums[0]; r.boxYMin = nums[1]; r.boxYMax = nums[2]; }
    else if (key === "splash") { r.splashR = nums[0]; r.splashDx = nums[1]; r.splashDy = nums[2]; }
    else if (key === "physics") { r.grav = nums[0]; r.vmax = nums[1]; r.ticks = nums[2]; r.dt = 1 / nums[2]; }
    else if (key === "flight") { r.flightMax = nums[0]; }
    else if (key === "crater") { r.craterR = nums[0]; }
    else if (key === "wind") { r.maxWind = nums[0]; }
    else if (key === "winscore") { r.winScore = nums[0]; }
    else if (key === "turntimeout") { r.turnTimeout = nums[0]; }
  }
  return r;
}

function simThrowFromRules(rules, sky, pos, wind, seat, ang, pwr) {
  const s = seat === 1 ? 1 : -1;
  const x0 = pos[seat].x + s * rules.launchDx;
  const y0 = pos[seat].y + rules.launchDy;
  const v = (rules.vmax * pwr) / 100;
  const rad = (ang * Math.PI) / 180;
  let cx = Math.floor(x0 + 0.5);
  let cy = Math.floor(y0 + 0.5);
  const splashR2 = rules.splashR * rules.splashR;
  let t = 0;
  while (t < rules.flightMax) {
    t += rules.dt;
    const nx = x0 + s * v * Math.cos(rad) * t + 0.5 * wind * t * t;
    const ny = y0 + v * Math.sin(rad) * t - 0.5 * rules.grav * t * t;
    const tx = Math.floor(nx + 0.5);
    const ty = Math.floor(ny + 0.5);
    const dx = Math.abs(tx - cx);
    const dy = Math.abs(ty - cy);
    const sx = tx > cx ? 1 : -1;
    const sy = ty > cy ? 1 : -1;
    const tDX = dx === 0 ? 1e9 : 1 / dx;
    const tDY = dy === 0 ? 1e9 : 1 / dy;
    let tMaxX = tDX * 0.5;
    let tMaxY = tDY * 0.5;
    while (cx !== tx || cy !== ty) {
      if (tMaxX < tMaxY) {
        cx += sx;
        tMaxX += tDX;
      } else {
        cy += sy;
        tMaxY += tDY;
      }
      if (cx < 0 || cx >= rules.w || cy < 0) return `IMPACT ${cx} ${cy} OFF`;
      if (cy < rules.h) {
        for (let q = 1; q <= 2; q++) {
          if (
            cx >= pos[q].x - rules.boxHalfW && cx <= pos[q].x + rules.boxHalfW &&
            cy >= pos[q].y + rules.boxYMin && cy <= pos[q].y + rules.boxYMax
          ) {
            return `IMPACT ${cx} ${cy} PLAYER ${q}`;
          }
        }
        if (sky[cy * rules.w + cx] > 0) {
          for (let q = 1; q <= 2; q++) {
            const ddx = pos[q].x + rules.splashDx - cx;
            const ddy = pos[q].y + rules.splashDy - cy;
            if (ddx * ddx + ddy * ddy <= splashR2) return `IMPACT ${cx} ${cy} PLAYER ${q}`;
          }
          return `IMPACT ${cx} ${cy} SKY`;
        }
      }
    }
  }
  return `IMPACT ${Math.floor(x0 + 0.5)} ${Math.floor(y0 + 0.5)} OFF`;
}

function replaySpectatorStream(rules, lines) {
  const sky = new Uint8Array(rules.w * rules.h);
  const pos = { 1: { x: 0, y: 0 }, 2: { x: 0, y: 0 } };
  let wind = 0;
  let lastShot = null;
  let total = 0;
  let matched = 0;
  const mismatches = [];
  for (const line of lines) {
    const parts = line.split(" ");
    const cmd = parts[0];
    if (cmd === "SEED") {
      sky.fill(0);
    } else if (cmd === "SKY") {
      const [bx, bw, bh] = parts.slice(1).map(Number);
      for (let x = bx; x < bx + bw; x++) {
        for (let y = 0; y < bh; y++) sky[y * rules.w + x] = 1;
      }
    } else if (cmd === "POS") {
      pos[Number(parts[1])] = { x: Number(parts[2]), y: Number(parts[3]) };
    } else if (cmd === "WIND") {
      wind = Number(parts[1]);
    } else if (cmd === "SHOT") {
      lastShot = { seat: Number(parts[1]), ang: Number(parts[2]), pwr: Number(parts[3]) };
    } else if (cmd === "IMPACT") {
      check(lastShot !== null, `IMPACT without SHOT: ${line}`);
      const predicted = simThrowFromRules(rules, sky, pos, wind, lastShot.seat, lastShot.ang, lastShot.pwr);
      total++;
      if (predicted === line) matched++;
      else mismatches.push({ shot: lastShot, expected: line, predicted });
      lastShot = null;
    } else if (cmd === "CRATER") {
      const [xc, yc, r] = parts.slice(1).map(Number);
      const r2 = r * r;
      for (let y = Math.max(0, yc - r); y <= Math.min(rules.h - 1, yc + r); y++) {
        const dy = y - yc;
        for (let x = Math.max(0, xc - r); x <= Math.min(rules.w - 1, xc + r); x++) {
          const dx = x - xc;
          if (dx * dx + dy * dy <= r2) sky[y * rules.w + x] = 0;
        }
      }
    }
  }
  return { total, matched, mismatches };
}

async function testRulesAndReplay() {
  // 1. RULES reflects live CLI settings, does not claim a seat, and never sends RULE unasked.
  await withServer(["--seed", "3001", "--win-score", "2", "--turn-timeout", "45", "--seat-wait", "30"], async (join) => {
    const c = await join("");
    await c.waitFor((l) => l === "HELLO qbarrage 1", "rules HELLO");
    await sleep(60);
    check(!c.all.some((l) => l.startsWith("RULE ")), "no RULE sent before requested");
    c.sendRaw("RULES\n");
    await c.waitFor((l) => l === "RULE end", "RULE end");
    check(!c.all.some((l) => l.startsWith("SEAT ")), "RULES does not claim a seat");
    check(c.all.every((l) => l.length <= 120), "all RULE lines fit within 120 bytes");
    const r = parseRulesLines(c.all);
    assert.equal(r.winScore, 2);
    assert.equal(r.turnTimeout, 45);
    c.sendRaw("HELP\n");
    const help = await c.waitFor((l) => l.startsWith("INFO COMMANDS:"), "HELP lists RULES");
    check(help.includes("RULES") && help.length <= 120, `HELP check failed: ${help}`);
  });

  // 2. Spectator captures across seeded matches: 100% IMPACT match from RULES alone,
  // and negative control with launchDy + 1 must fail.
  const seeds = [3001, 3002, 3003, 3004, 3005, 3006, 3007, 3008, 3009, 3010];
  let rules = null;
  const captures = [];
  for (const seed of seeds) {
    await withServer(["--seed", String(seed), "--vs-ai", "3"], async (join, srv) => {
      const spec = await join("");
      await spec.waitFor((l) => l === "HELLO qbarrage 1", `seed ${seed} spec HELLO`);
      spec.sendRaw("RULES\n");
      await spec.waitFor((l) => l === "RULE end", `seed ${seed} RULE end`);
      const parsed = parseRulesLines(spec.all);
      if (!rules) rules = parsed;
      else assert.deepEqual(parsed, rules, `RULES stayed consistent on seed ${seed}`);
      spec.sendRaw("WATCH\n");
      await spec.waitFor((l) => l === "SPEC", `seed ${seed} SPEC`);
      await playReference(srv.port);
      await spec.waitFor((l) => l === "BYE match complete", `seed ${seed} spec BYE`, 10000);
      captures.push({ seed, lines: [...spec.all] });
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      check(srv.proc.exitCode === 0, `seed ${seed} server exited cleanly`);
    });
  }

  let total = 0;
  let exactMatched = 0;
  let shiftedMatched = 0;
  const shiftedRules = { ...rules, launchDy: rules.launchDy + 1 };
  for (const cap of captures) {
    const exact = replaySpectatorStream(rules, cap.lines);
    check(
      exact.matched === exact.total,
      `seed ${cap.seed} exact RULES mismatch: ${JSON.stringify(exact.mismatches.slice(0, 3))}`
    );
    const shifted = replaySpectatorStream(shiftedRules, cap.lines);
    total += exact.total;
    exactMatched += exact.matched;
    shiftedMatched += shifted.matched;
  }
  check(total >= 50, `expected at least 50 throws replayed, got ${total}`);
  check(exactMatched === total, `expected 100% IMPACT match, got ${exactMatched}/${total}`);
  check(
    shiftedMatched < total,
    `negative control (launchDy + 1) unexpectedly matched all ${total} throws`
  );
  console.log(
    `[ok] RULES replay: ${exactMatched}/${total} IMPACT lines matched from RULES alone; ` +
    `negative control (launchDy+1): ${shiftedMatched}/${total}`
  );
}

function parseArenaRecords(lines) {
  const rounds = [];
  let arena = null;
  let verdict = null;
  let stop = null;
  const refs = {};
  let curSnap = null;
  const snapshots = new Map();
  for (const line of lines) {
    check(line.length <= 120, `server line exceeds 120 bytes (${line.length}): ${line}`);
    if (line.startsWith("ROUND ")) {
      curSnap = { round: Number(line.split(" ")[1]), sky: [], pos: [], wind: "" };
      snapshots.set(curSnap.round, curSnap);
    } else if (curSnap) {
      if (line.startsWith("SKY ")) curSnap.sky.push(line);
      else if (line.startsWith("POS ")) curSnap.pos.push(line);
      else if (line.startsWith("WIND ")) curSnap.wind = line;
    }
    if (!line.startsWith("RESULT ")) continue;
    const mRound = line.match(
      /^RESULT round (\d+) pair (\d+) leg ([12]) agent_seat ([12]) winner (A|B|DRAW) reason (hit|forfeit|unfinished)$/
    );
    if (mRound) {
      rounds.push({
        round: Number(mRound[1]),
        pair: Number(mRound[2]),
        leg: Number(mRound[3]),
        agentSeat: Number(mRound[4]),
        winner: mRound[5],
        reason: mRound[6],
      });
      continue;
    }
    const mArena = line.match(
      /^RESULT arena wins (\d+) losses (\d+) unfinished (\d+) total (\d+) rate ([\d.]+)% ci ([\d.]+)% ([\d.]+)%$/
    );
    if (mArena) {
      arena = {
        wins: Number(mArena[1]),
        losses: Number(mArena[2]),
        unfinished: Number(mArena[3]),
        total: Number(mArena[4]),
        rate: Number(mArena[5]),
        lo: Number(mArena[6]),
        hi: Number(mArena[7]),
      };
      continue;
    }
    const mVerd = line.match(
      /^RESULT verdict (A_stronger|B_stronger|inconclusive) ci_method (wilson95|clopper_pearson_upper95)$/
    );
    if (mVerd) {
      verdict = { verdict: mVerd[1], ciMethod: mVerd[2] };
      continue;
    }
    const mStop = line.match(/^RESULT stop pairs (\d+) max (\d+) evalue ([\d.]+)$/);
    if (mStop) {
      stop = {
        pairs: Number(mStop[1]),
        max: Number(mStop[2]),
        evalue: Number(mStop[3]),
      };
      continue;
    }
    const mRef = line.match(
      /^RESULT ref (floor|ceiling) wins (\d+) losses (\d+) unfinished (\d+) total (\d+) rate ([\d.]+)% ci ([\d.]+)% ([\d.]+)%$/
    );
    if (mRef) {
      refs[mRef[1]] = {
        wins: Number(mRef[2]),
        losses: Number(mRef[3]),
        unfinished: Number(mRef[4]),
        total: Number(mRef[5]),
        rate: Number(mRef[6]),
        lo: Number(mRef[7]),
        hi: Number(mRef[8]),
      };
      continue;
    }
    throw new Error(`unexpected RESULT line: ${line}`);
  }
  return { rounds, arena, verdict, stop, refs, snapshots };
}

function computeArenaInterval(wins, losses) {
  const decisive = wins + losses;
  const nEff = decisive / 2;
  let wantRate, wantLo, wantHi, wantMethod;
  if (decisive === 0) {
    wantRate = 50; wantLo = 0; wantHi = 100; wantMethod = "wilson95";
  } else if (wins === 0) {
    wantRate = 0; wantLo = 0; wantHi = (1 - Math.pow(0.05, 1 / nEff)) * 100;
    wantMethod = "clopper_pearson_upper95";
  } else if (losses === 0) {
    wantRate = 100; wantLo = Math.pow(0.05, 1 / nEff) * 100; wantHi = 100;
    wantMethod = "clopper_pearson_upper95";
  } else {
    const m = wins / decisive;
    const z = 1.96;
    const d = 1 + (z * z) / nEff;
    const mid = (m + (z * z) / (2 * nEff)) / d;
    const half = (z / d) * Math.sqrt((m * (1 - m)) / nEff + (z * z) / (4 * nEff * nEff));
    wantRate = m * 100;
    wantLo = Math.max(0, mid - half) * 100;
    wantHi = Math.min(1, mid + half) * 100;
    wantMethod = "wilson95";
  }
  const wantVerd = wantLo > 50 ? "A_stronger" : wantHi < 50 ? "B_stronger" : "inconclusive";
  return { wantRate, wantLo, wantHi, wantMethod, wantVerd };
}

function verifyArenaRowMath(row, expectedTotal) {
  assert.equal(row.total, expectedTotal);
  assert.equal(row.wins + row.losses + row.unfinished, row.total);
  const { wantRate, wantLo, wantHi, wantMethod, wantVerd } = computeArenaInterval(row.wins, row.losses);
  check(Math.abs(row.rate - wantRate) <= 0.051, `rate ${row.rate} != ${wantRate}`);
  check(Math.abs(row.lo - wantLo) <= 0.051, `lo ${row.lo} != ${wantLo}`);
  check(Math.abs(row.hi - wantHi) <= 0.051, `hi ${row.hi} != ${wantHi}`);
  return { wantMethod, wantVerd };
}

function verifyArenaMath(parsed, expectedPairs) {
  const { rounds, arena, verdict, snapshots } = parsed;
  assert.equal(rounds.length, 2 * expectedPairs);
  assert.ok(arena && verdict, "missing RESULT arena or RESULT verdict");
  const { wantMethod, wantVerd } = verifyArenaRowMath(arena, 2 * expectedPairs);
  const pairSnaps = [];
  for (let p = 1; p <= expectedPairs; p++) {
    const r1 = rounds[2 * (p - 1)];
    const r2 = rounds[2 * (p - 1) + 1];
    assert.deepEqual([r1.round, r1.pair, r1.leg, r1.agentSeat], [2 * p - 1, p, 1, 1]);
    assert.deepEqual([r2.round, r2.pair, r2.leg, r2.agentSeat], [2 * p, p, 2, 2]);
    const s1 = snapshots.get(r1.round);
    const s2 = snapshots.get(r2.round);
    assert.ok(s1 && s2 && s1.sky.length > 0, `missing snapshots for pair ${p}`);
    assert.deepEqual(s2.sky, s1.sky, `pair ${p} leg 2 skyline differed from leg 1`);
    assert.deepEqual(s2.pos, s1.pos, `pair ${p} leg 2 positions differed from leg 1`);
    assert.equal(s2.wind, s1.wind, `pair ${p} leg 2 wind differed from leg 1`);
    pairSnaps.push(JSON.stringify({ sky: s1.sky, pos: s1.pos, wind: s1.wind }));
  }
  assert.equal(verdict.ciMethod, wantMethod);
  assert.equal(verdict.verdict, wantVerd);
  return pairSnaps;
}

async function testTcpArena() {
  // 1. CLI validation errors must exit 2
  const badClis = [
    ["--serve", "41960", "--arena"],
    ["--serve", "41960", "--arena", "0", "--vs-ai", "2"],
    ["--serve", "41960", "--arena", "-3", "--vs-ai", "2"],
    ["--serve", "41960", "--arena", "abc", "--vs-ai", "2"],
    ["--serve", "41960", "--arena", "5"],
    ["--arena", "5", "--vs-ai", "2"],
    ["--serve", "41960", "--arena-stop", "--vs-ai", "2"],
    ["--arena-stop"],
    ["--serve", "41960", "--ref-rows", "--vs-ai", "2"],
    ["--ref-rows"],
  ];
  for (const args of badClis) {
    await assert.rejects(execFileAsync(NETPLAY, args), (err) => err.code === 2);
  }

  // 2a. Known-good: reference agent on --arena 20 --vs-ai 2 --seed 7
  const runRef = async () => {
    let parsed, pairSnaps, srvOut;
    await withServer(["--arena", "20", "--vs-ai", "2", "--seed", "7"], async (join, srv) => {
      const spec = await join("WATCH", { wait: "SPEC" });
      const { stdout } = await execFileAsync(
        process.execPath,
        ["tools/example-agent/agent.mjs", "127.0.0.1", String(srv.port), "REF-ARENA"],
        { timeout: 30000 }
      );
      check(stdout.includes("seated as player 1") && stdout.includes("seated as player 2"), `reference agent did not swap seats: ${stdout}`);
      check(stdout.includes("server closed: BYE match complete"), `reference agent did not finish: ${stdout}`);
      await spec.waitFor((l) => l === "BYE match complete", "ref arena spec BYE", 10000);
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      srvOut = srv.getOut();
      parsed = parseArenaRecords(spec.all);
      pairSnaps = verifyArenaMath(parsed, 20);
      const byeIdx = spec.all.indexOf("BYE match complete");
      const arenaIdx = spec.all.findIndex((l) => l.startsWith("RESULT arena "));
      const verdIdx = spec.all.findIndex((l) => l.startsWith("RESULT verdict "));
      check(arenaIdx > 0 && verdIdx === arenaIdx + 1 && verdIdx < byeIdx, "RESULT arena/verdict must precede BYE");
      check(parsed.verdict.verdict === "A_stronger", `expected reference agent A_stronger, got ${JSON.stringify(parsed)}`);
      check(srvOut.includes("ARENA COMPLETE") && srvOut.includes("VERDICT: A is stronger"), `missing server summary: ${srvOut}`);
    });
    return { parsed, pairSnaps };
  };

  // 2b. Known-bad: FIRE 0 1 agent on --arena 20 --vs-ai 2 --seed 7
  const runBad = async () => {
    let parsed, pairSnaps;
    await withServer(["--arena", "20", "--vs-ai", "2", "--seed", "7"], async (join, srv) => {
      const c = await join("NAME FIRE01", { wait: "SEAT 1" });
      let seat = 1;
      const seenSeats = new Set([1]);
      while (true) {
        const line = await c.waitFor(
          (l) => l.startsWith("SEAT ") || l.startsWith("TURN ") || l.startsWith("BYE "),
          "bad agent arena event",
          10000
        );
        if (line.startsWith("SEAT ")) {
          seat = Number(line.split(" ")[1]);
          seenSeats.add(seat);
        } else if (line === `TURN ${seat}`) {
          c.sendRaw("FIRE 0 1\n");
        } else if (line.startsWith("BYE ")) {
          assert.equal(line, "BYE match complete");
          break;
        }
      }
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      assert.deepEqual([...seenSeats].sort(), [1, 2]);
      parsed = parseArenaRecords(c.all);
      pairSnaps = verifyArenaMath(parsed, 20);
      assert.equal(parsed.arena.wins, 0);
      assert.equal(parsed.arena.losses + parsed.arena.unfinished, 40);
      check(parsed.arena.losses >= 35, `expected FIRE 0 1 to lose almost all rounds: ${JSON.stringify(parsed.arena)}`);
      assert.equal(parsed.verdict.ciMethod, "clopper_pearson_upper95");
      assert.equal(parsed.verdict.verdict, "B_stronger");
      check(srv.getOut().includes("VERDICT: B is stronger"), `bad agent stdout missing B verdict: ${srv.getOut()}`);
    });
    return { parsed, pairSnaps };
  };

  // 3. Built-in --bot (tier 1) vs --vs-ai 3 on --arena 20 --seed 7 agrees with --bench 40 --t1 1 --t2 3 --seed 7
  const runBotAndBenchParity = async () => {
    let parsed;
    const benchPromise = execFileAsync(NETPLAY, ["--bench", "40", "--t1", "1", "--t2", "3", "--seed", "7"]);
    await withServer(["--arena", "20", "--vs-ai", "3", "--seed", "7"], async (join, srv) => {
      const spec = await join("WATCH", { wait: "SPEC" });
      const bot = spawn(NETPLAY, ["--bot", `127.0.0.1:${srv.port}`, "--tier", "1"], { stdio: ["ignore", "pipe", "pipe"] });
      let botOut = "";
      bot.stdout.on("data", (d) => (botOut += d.toString()));
      bot.stderr.on("data", (d) => (botOut += d.toString()));
      const botExit = new Promise((r) => bot.on("exit", r));
      try {
        await spec.waitFor((l) => l === "BYE match complete", "bot arena spec BYE", 30000);
        const code = await Promise.race([botExit, sleep(5000).then(() => -1)]);
        assert.equal(code, 0, `--bot failed in arena mode (exit ${code}): ${botOut}`);
        for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
        assert.equal(srv.proc.exitCode, 0);
        parsed = parseArenaRecords(spec.all);
        verifyArenaMath(parsed, 20);
        assert.equal(parsed.verdict.verdict, "B_stronger");
      } finally {
        bot.kill();
        await waitForExit(bot);
      }
    });
    const { stdout: benchOut } = await benchPromise;
    const mBench = benchOut.match(/A SCORE=([\d.]+)%  95% INTERVAL=([\d.]+)% TO ([\d.]+)%/);
    check(Boolean(mBench) && benchOut.includes("VERDICT: B is stronger"), `bench parity output invalid: ${benchOut}`);
    const benchLo = Number(mBench[2]), benchHi = Number(mBench[3]);
    check(
      parsed.arena.lo <= benchHi && benchLo <= parsed.arena.hi,
      `arena CI [${parsed.arena.lo}%, ${parsed.arena.hi}%] does not overlap --bench CI [${benchLo}%, ${benchHi}%]`
    );
    return { parsed, benchLo, benchHi };
  };

  // 4. Turn-timeout forfeit in arena mode (--arena 1 --turn-timeout 2)
  const runForfeit = async () => {
    await withServer(["--arena", "1", "--vs-ai", "2", "--seed", "7", "--turn-timeout", "2"], async (join, srv) => {
      const silent = await join("PLAY", { wait: "SEAT 1" });
      await silent.waitFor((l) => l === "BYE match complete", "forfeit arena BYE", 12000);
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      const parsed = parseArenaRecords(silent.all);
      verifyArenaMath(parsed, 1);
      assert.deepEqual(parsed.rounds.map((r) => [r.winner, r.reason]), [["B", "forfeit"], ["B", "forfeit"]]);
      assert.equal(parsed.arena.wins, 0);
      assert.equal(parsed.arena.losses, 2);
      assert.equal(parsed.verdict.ciMethod, "clopper_pearson_upper95");
      assert.equal(parsed.verdict.verdict, "inconclusive");
    });
  };

  // 5. Floor and ceiling reference rows (--ref-rows) on --arena and --bench
  const runRefRows = async () => {
    let parsed;
    const benchRefPromise = execFileAsync(NETPLAY, ["--bench", "10", "--t1", "1", "--t2", "2", "--seed", "7", "--ref-rows"], { timeout: 30000 });
    await withServer(["--arena", "6", "--vs-ai", "2", "--seed", "7", "--ref-rows"], async (join, srv) => {
      const spec = await join("WATCH", { wait: "SPEC" });
      const { stdout } = await execFileAsync(
        process.execPath,
        ["tools/example-agent/agent.mjs", "127.0.0.1", String(srv.port), "REF-SCALE"],
        { timeout: 30000 }
      );
      check(stdout.includes("RESULT ref floor ") && stdout.includes("RESULT ref ceiling "), `agent did not log ref rows: ${stdout}`);
      await spec.waitFor((l) => l === "BYE match complete", "ref-rows spec BYE", 15000);
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      parsed = parseArenaRecords(spec.all);
      verifyArenaMath(parsed, 6);
      check(Boolean(parsed.refs.floor && parsed.refs.ceiling), `missing floor/ceiling refs: ${JSON.stringify(parsed.refs)}`);
      verifyArenaRowMath(parsed.refs.floor, 12);
      verifyArenaRowMath(parsed.refs.ceiling, 12);
      check(
        parsed.refs.ceiling.rate >= parsed.refs.floor.rate,
        `ceiling (${parsed.refs.ceiling.rate}%) below floor (${parsed.refs.floor.rate}%)`
      );
      const verdIdx = spec.all.findIndex((l) => l.startsWith("RESULT verdict "));
      const floorIdx = spec.all.findIndex((l) => l.startsWith("RESULT ref floor "));
      const ceilIdx = spec.all.findIndex((l) => l.startsWith("RESULT ref ceiling "));
      const byeIdx = spec.all.indexOf("BYE match complete");
      check(verdIdx > 0 && floorIdx > verdIdx && ceilIdx === floorIdx + 1 && ceilIdx < byeIdx, "RESULT ref order invalid");
      const srvOut = srv.getOut();
      check(srvOut.includes("REF FLOOR(55-DEG)") && srvOut.includes("REF CEILING(EXACT)"), `server stdout missing ref rows: ${srvOut}`);
    });
    const { stdout: benchRefOut } = await benchRefPromise;
    check(benchRefOut.includes("REF FLOOR(55-DEG)") && benchRefOut.includes("REF CEILING(EXACT)") && benchRefOut.includes("BENCHMARK COMPLETE"), `bench --ref-rows missing output: ${benchRefOut}`);
    return parsed;
  };

  // 6. Optional sequential stopping (--arena-stop): lopsided bad, lopsided good, and equal control
  const runSequentialStop = async () => {
    // 6a. FIRE 0 1 vs tier 2 on --arena 30 --arena-stop must stop early on a completed pair boundary
    let badStopParsed;
    await withServer(["--arena", "30", "--vs-ai", "2", "--seed", "7", "--arena-stop"], async (join, srv) => {
      const c = await join("NAME STOPBAD", { wait: "SEAT 1" });
      let seat = 1;
      while (true) {
        const line = await c.waitFor(
          (l) => l.startsWith("SEAT ") || l.startsWith("TURN ") || l.startsWith("BYE "),
          "stop bad event",
          10000
        );
        if (line.startsWith("SEAT ")) seat = Number(line.split(" ")[1]);
        else if (line === `TURN ${seat}`) c.sendRaw("FIRE 0 1\n");
        else if (line.startsWith("BYE ")) {
          assert.equal(line, "BYE match complete");
          break;
        }
      }
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      badStopParsed = parseArenaRecords(c.all);
      check(Boolean(badStopParsed.stop), "expected early stop for FIRE 0 1 on --arena 30 --arena-stop");
      check(badStopParsed.stop.pairs >= 9 && badStopParsed.stop.pairs < 30 && badStopParsed.stop.max === 30, `unexpected stop pairs: ${JSON.stringify(badStopParsed.stop)}`);
      check(badStopParsed.stop.evalue >= 40.0, `evalue below threshold: ${JSON.stringify(badStopParsed.stop)}`);
      verifyArenaMath(badStopParsed, badStopParsed.stop.pairs);
      assert.equal(badStopParsed.verdict.verdict, "B_stronger");
      check(srv.getOut().includes("EARLY STOP:"), `missing EARLY STOP summary: ${srv.getOut()}`);
    });

    // 6b. Reference agent vs tier 2 on --arena 30 --arena-stop stops early with A_stronger
    let goodStopParsed;
    await withServer(["--arena", "30", "--vs-ai", "2", "--seed", "7", "--arena-stop"], async (join, srv) => {
      const spec = await join("WATCH", { wait: "SPEC" });
      const { stdout } = await execFileAsync(
        process.execPath,
        ["tools/example-agent/agent.mjs", "127.0.0.1", String(srv.port), "STOPGOOD"],
        { timeout: 30000 }
      );
      check(stdout.includes("RESULT stop pairs "), `agent did not log RESULT stop: ${stdout}`);
      await spec.waitFor((l) => l === "BYE match complete", "stop good BYE", 15000);
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      goodStopParsed = parseArenaRecords(spec.all);
      check(Boolean(goodStopParsed.stop) && goodStopParsed.stop.pairs < 30 && goodStopParsed.stop.evalue >= 40.0, `expected early stop for ref agent: ${JSON.stringify(goodStopParsed.stop)}`);
      verifyArenaMath(goodStopParsed, goodStopParsed.stop.pairs);
      assert.equal(goodStopParsed.verdict.verdict, "A_stronger");
    });

    // 6c. Equal tiers (--bot --tier 2 vs --vs-ai 2 --arena 12 --arena-stop) must not falsely declare a winner
    let eqStopParsed;
    await withServer(["--arena", "12", "--vs-ai", "2", "--seed", "7", "--arena-stop"], async (join, srv) => {
      const spec = await join("WATCH", { wait: "SPEC" });
      const bot = spawn(NETPLAY, ["--bot", `127.0.0.1:${srv.port}`, "--tier", "2"], { stdio: ["ignore", "pipe", "pipe"] });
      const botExit = new Promise((r) => bot.on("exit", r));
      try {
        await spec.waitFor((l) => l === "BYE match complete", "stop equal BYE", 30000);
        assert.equal(await Promise.race([botExit, sleep(5000).then(() => -1)]), 0);
        for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
        assert.equal(srv.proc.exitCode, 0);
        eqStopParsed = parseArenaRecords(spec.all);
        assert.equal(eqStopParsed.stop, null, `equal tiers falsely early-stopped: ${JSON.stringify(eqStopParsed)}`);
        verifyArenaMath(eqStopParsed, 12);
        assert.equal(eqStopParsed.verdict.verdict, "inconclusive");
      } finally {
        bot.kill();
        await waitForExit(bot);
      }
    });
    return { badStopParsed, goodStopParsed, eqStopParsed };
  };

  // 7. Negative controls: premature QUIT fails closed (no partial verdict) + bad FIRE rejected without corrupting pair
  const runNegativeControls = async () => {
    // 7a. Premature QUIT mid-arena must NOT emit RESULT arena or RESULT verdict
    await withServer(["--arena", "5", "--vs-ai", "2", "--seed", "7"], async (join, srv) => {
      const spec = await join("WATCH", { wait: "SPEC" });
      const quitter = await join("NAME QUITTER", { wait: "SEAT 1" });
      await quitter.waitFor((l) => l === "TURN 1", "quitter TURN 1", 6000);
      quitter.sendRaw("FIRE 999 1\n");
      const err1 = await quitter.waitFor((l) => l.startsWith("ERR "), "bad angle ERR", 4000);
      check(err1.includes("range"), `unexpected range ERR: ${err1}`);
      quitter.sendRaw("FIRE abc def\n");
      const err2 = await quitter.waitFor((l) => l.startsWith("ERR "), "bad int ERR", 4000);
      check(err2.includes("integers"), `unexpected int ERR: ${err2}`);
      quitter.sendRaw("QUIT\n");
      await spec.waitFor((l) => l === "BYE player 1 quit", "spec sees premature quit BYE", 6000);
      for (let i = 0; srv.proc.exitCode === null && i < 200; i++) await sleep(20);
      assert.equal(srv.proc.exitCode, 0);
      check(!spec.all.some((l) => l.startsWith("RESULT arena ")), "premature quit must not emit RESULT arena");
      check(!spec.all.some((l) => l.startsWith("RESULT verdict ")), "premature quit must not emit RESULT verdict");
    });
  };

  const [refRes, badRes, botRes, , refRowRes, stopRes] = await Promise.all([
    runRef(),
    runBad(),
    runBotAndBenchParity(),
    runForfeit(),
    runRefRows(),
    runSequentialStop(),
    runNegativeControls(),
  ]);

  // Both agents faced the exact same 20 skylines and winds for --seed 7
  assert.deepEqual(refRes.pairSnaps, badRes.pairSnaps, "same seed must give identical 20 paired skylines across agents");

  // Planted negative controls on verifyArenaMath: must fail closed on skyline drift, seat bias, or bad CI/verdict
  const cloneParsed = (src) => ({
    rounds: src.rounds.map((r) => ({ ...r })),
    arena: { ...src.arena },
    verdict: { ...src.verdict },
    snapshots: new Map([...src.snapshots.entries()].map(([k, v]) => [k, { ...v, sky: [...v.sky], pos: [...v.pos] }])),
  });
  const driftSky = cloneParsed(refRes.parsed);
  driftSky.snapshots.get(2).sky[0] = "SKY 0 50 199";
  assert.throws(() => verifyArenaMath(driftSky, 20), /skyline differed/);

  const driftWind = cloneParsed(refRes.parsed);
  driftWind.snapshots.get(2).wind = "WIND 99";
  assert.throws(() => verifyArenaMath(driftWind, 20), /wind differed/);

  const seatBias = cloneParsed(refRes.parsed);
  seatBias.rounds[1].agentSeat = 1;
  assert.throws(() => verifyArenaMath(seatBias, 20));

  const badVerdict = cloneParsed(refRes.parsed);
  badVerdict.verdict.verdict = "B_stronger";
  assert.throws(() => verifyArenaMath(badVerdict, 20));

  console.log(
    `[ok] TCP arena (--arena 20 --seed 7): ref=${refRes.parsed.arena.wins}/${refRes.parsed.arena.total} (${refRes.parsed.arena.rate}%, ` +
    `CI ${refRes.parsed.arena.lo}%..${refRes.parsed.arena.hi}% ${refRes.parsed.verdict.ciMethod}, ${refRes.parsed.verdict.verdict}); ` +
    `FIRE01=${badRes.parsed.arena.wins}/${badRes.parsed.arena.total} (${badRes.parsed.verdict.verdict}); ` +
    `botT1vsT3=${botRes.parsed.arena.wins}/${botRes.parsed.arena.total} CI [${botRes.parsed.arena.lo}%,${botRes.parsed.arena.hi}%] overlaps --bench [${botRes.benchLo}%,${botRes.benchHi}%]; ` +
    `ref-rows(6p) floor=${refRowRes.refs.floor.rate}% ceiling=${refRowRes.refs.ceiling.rate}%; ` +
    `seq-stop(30p) bad=${stopRes.badStopParsed.stop.pairs}p(e=${stopRes.badStopParsed.stop.evalue}) good=${stopRes.goodStopParsed.stop.pairs}p(e=${stopRes.goodStopParsed.stop.evalue}) equal=12p/inconclusive; ` +
    `forfeit+negative-controls passed`
  );
}

async function main() {
  await testPuzzles();
  // Each suite starts its own server on an OS-assigned free port; bound concurrency
  // so 2-vCPU CI runners do not starve server startup timers.
  const suites = [
    testPolicy,
    testTurnGap,
    testTickCoalescingAndFraming,
    testRulesAndReplay,
    testArenaBench,
    testTcpArena,
    testLoopbackPolicyLive,
    testProtocolAndFuzz,
    testRealBotVsTelnetMatch,
    testWatchersNeverPlay,
    testSeatsStayReserved,
    testExampleAgentVsServerAiAndKeepAlive,
    testBlockedThrows,
    testLogTrouble,
    testRateLimitSparesThrows,
    testAgentRetries,
    testQuickWatcherIsNotSeated,
    testFullHouse,
    testKeepAliveQueue,
    testMatchEndGoodbyes,
    testMatchEndWatcher,
    testNameLeavesWithPlayer,
    testLongBurst,
    testWebPageIsNotAPlayer,
    testFloodIsClosed,
    testAbsentPlayers,
  ];
  const failed = [];
  let next = 0;
  const workers = Math.min(8, Math.max(4, os.availableParallelism()));
  await Promise.all(Array.from({ length: workers }, async () => {
    while (next < suites.length) {
      const fn = suites[next++];
      try {
        await fn();
      } catch (err) {
        failed.push(err.message);
      }
    }
  }));
  if (failed.length > 0) throw new Error(failed.join("\n"));
  console.log("NETPLAY TESTS PASS (all suites green)");
}

main().catch((err) => {
  console.error("NETPLAY TESTS FAIL:", err.message);
  process.exit(1);
});
