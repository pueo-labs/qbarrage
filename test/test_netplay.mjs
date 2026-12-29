#!/usr/bin/env node
// Automated end-to-end TCP protocol, fragmentation, Telnet IAC, spectator,
// malformed-input, policy, and bot-match test suite for NETPLAY.BAS.

import { opening } from "./puzzle.mjs";
import net from "node:net";
import assert from "node:assert/strict";
import { timingTrace, watchTiming } from "./turn_gap.mjs";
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

class LineClient {
  constructor(port) {
    this.port = port;
    this.lines = [];
    this.all = []; // every line, kept in order
    this.waiters = [];
    this.buf = "";
    this.closed = false;
  }

  connect() {
    return new Promise((resolve, reject) => {
      this.sock = net.createConnection({ host: "127.0.0.1", port: this.port }, resolve);
      this.sock.on("error", reject);
      this.sock.on("data", (chunk) => {
        this.buf += chunk.toString("latin1");
        while (true) {
          const idx = this.buf.indexOf("\n");
          if (idx < 0) break;
          let line = this.buf.slice(0, idx);
          if (line.endsWith("\r")) line = line.slice(0, -1);
          this.buf = this.buf.slice(idx + 1);
          this.lines.push(line);
          this.all.push(line);
          this._flushWaiters();
        }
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

async function startServer(args) {
  const proc = spawn(NETPLAY, args, { stdio: ["ignore", "pipe", "pipe"] });
  let out = "";
  proc.stdout.on("data", (d) => (out += d.toString()));
  proc.stderr.on("data", (d) => (out += d.toString()));
  const deadline = Date.now() + 5000;
  while (Date.now() < deadline) {
    if (out.includes("LISTENING ON PORT")) return { proc, getOut: () => out };
    if (proc.exitCode !== null) throw new Error(`Server exited early (${proc.exitCode}): ${out}`);
    await sleep(50);
  }
  proc.kill();
  throw new Error(`Server did not start listening in time: ${out}`);
}

async function testPolicy() {
  const out = execFileSync(NETPLAY, ["--test-policy"], { encoding: "utf8" }).trim();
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
  const port = 41995;
  const srv = await startServer(["--serve", String(port), "--seed", "5"]);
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
  }
}

async function testProtocolAndFuzz() {
  const port = 41992;
  const srv = await startServer(["--serve", String(port), "--seed", "4242", "--win-score", "1"]);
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
  const port = 41996;
  const srv = await startServer(["--serve", String(port), "--seed", "4242", "--vs-ai", "1", "--win-score", "2", "--seat-wait", "1"]);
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
  }
}

async function testSeatsStayReserved() {
  const port = 41997;
  const srv = await startServer(["--serve", String(port), "--seed", "9", "--seat-wait", "30"]);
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
  }
}

async function testRealBotVsTelnetMatch() {
  const port = 41993;
  const srv = await startServer(["--serve", String(port), "--seed", "777", "--win-score", "1"]);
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
    if (botProc) botProc.kill();
    srv.proc.kill();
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
  async function series(port, control) {
    const file = path.join(logDir, `${port}.log`);
    const args = ["--seed", String(seeds[0]), "--win-score", "1", "--vs-ai", "2", "--keep-alive", "--log", file];
    await withServer(port, args, async (join) => {
      for (let i = 0; i < matches; i++) {
        if (i) await sleep(400);
        if (control) await playWithoutAiming(join);
        else await playReference(port);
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
    const control = await series(41973, true);
    check(!passes(control), `FIRE 0 1 passed the aim threshold: ${control}/${matches}`);
    const wins = await series(41994, false);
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
  const port = 41974;
  let longest = 0, wins = 0;
  try {
    for (let seed = 2001; seed <= 2060; seed++) {
      const file = path.join(dir, seed + ".log");
      const args = ["--seed", String(seed), "--vs-ai", "3", "--log", file];
      await withServer(port, args, async (_, srv) => {
        await playReference(port);
        // Wait for the listener to close before reusing its port.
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
async function withServer(port, args, fn) {
  const srv = await startServer(["--serve", String(port), ...args]);
  const all = [];
  const join = async (first = "", opts = {}) => {
    const c = new LineClient(port);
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
    srv.proc.kill();
  }
}

async function testLogTrouble() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-log-"));
  try {
    // A log that cannot be opened is reported before anyone connects
    const bad = spawn(NETPLAY, ["--serve", "41981", "--log", path.join(dir, "missing", "a.log")], { stdio: ["ignore", "pipe", "pipe"] });
    let out = "";
    bad.stdout.on("data", (d) => (out += d));
    const code = await Promise.race([new Promise((r) => bad.on("exit", r)), sleep(4000).then(() => "still running")]);
    bad.kill();
    check(code === 1 && out.includes("ERROR: cannot write the log file"), `unusable log at start: exit ${code}, ${out}`);

    // A log that fails later is switched off, and the match goes on
    const file = path.join(dir, "b.log");
    await withServer(41982, ["--seed", "42", "--log", file], async (join, srv) => {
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
  await withServer(41983, ["--seed", "42"], async (join) => {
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
  await withServer(41984, ["--seat-wait", "0", "--vs-ai", "1"], async (join) => {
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
  await withServer(41985, ["--seat-wait", "30"], async (join) => {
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
    await withServer(41986, ["--vs-ai", "1", "--win-score", "1", "--keep-alive", "--seat-wait", "60", "--seed", "42"], async (join) => {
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
  await withServer(41989, ["--vs-ai", "1", "--win-score", "1", "--seat-wait", "60", "--seed", "42"], async (join, srv) => {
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
  await withServer(41990, ["--vs-ai", "1", "--win-score", "1", "--keep-alive", "--seat-wait", "0", "--seed", "42"], async (join) => {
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
  await withServer(41987, ["--win-score", "1", "--seed", "42"], async (join) => {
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
  await withServer(41988, ["--seat-wait", "30"], async (join) => {
    const c = await join("PLAY", { wait: "SEAT 1" });
    c.sendRaw(("x".repeat(3000) + "\n").repeat(6) + "PING\n");
    await c.waitFor((l) => l === "PONG", "the end of an 18 KB burst is still read");
    check(c.all.filter((l) => l === "ERR line exceeds 120 bytes").length === 6, "each long line is answered once");
  });
  console.log("[ok] a burst larger than one read loses nothing");
}

async function testWebPageIsNotAPlayer() {
  await withServer(41971, ["--seat-wait", "30"], async (join) => {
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
  await withServer(41972, ["--seat-wait", "30"], async (join) => {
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
  await withServer(41991, ["--turn-timeout", "1", "--keep-alive"], async (join) => {
    const p1 = await join("PLAY", { wait: "SEAT 1" });
    const p2 = await join("PLAY", { wait: "SEAT 2" });
    await p1.waitFor((l) => l === "BYE player 1 is away", "three forfeits end the match", 15000);
    await p2.until(() => p2.closed, "both seats are freed");
    check(p2.all.filter((l) => l === "INFO P1 FORFEITED TURN (TIMEOUT)").length === 3, "after exactly three");
    await join("PLAY", { wait: "SEAT 1" });
  });
  await withServer(41979, ["--lobby-wait", "1", "--seat-wait", "2"], async (join) => {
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
  await withServer(41998, ["--vs-ai", "2", "--seed", "4242"], async () => {
    const ready = Promise.withResolvers();
    const [live] = await Promise.all([
      watchTiming("127.0.0.1", 41998, ready.resolve),
      ready.promise.then(() => playReference(41998)),
    ]);
    assert.equal(live.throws.at(-1).end, "match");
    assert.ok(live.throws.some((t) => t.end === "round"));
    assert.ok(live.throws.every((t) => t.gapMs >= 0 && t.shotEvent <= t.endEvent));
    assert.ok(
      live.throws.every((t) => t.shotEvent === t.endEvent),
      `throw records split across TCP data events: ${JSON.stringify(live)}`
    );
    assert.ok(
      live.events <= live.throws.length + 4,
      `expected at most one TCP data event per tick (<= ${live.throws.length + 4}), got ${live.events}: ${JSON.stringify(live)}`
    );
    console.log("[ok] loopback spectator timing", JSON.stringify(live));
  });
}

// Cross-check published cards with untouched starts, then play their answers.
// Each shot has a separate server so a previous crater cannot affect it.
async function testPuzzles() {
  const docs = name => fs.readFileSync(new URL("../docs/" + name, import.meta.url), "utf8");
  const cards = name => docs(name).split(/\r?\n/).filter(s => /^\| \d+ /.test(s))
    .map(s => s.slice(2, -2).split(" | "));
  const questions = cards("puzzles.md"), answers = cards("puzzle-key.md");
  const roofs = docs("puzzle-roofs.txt").trim().split(/\r?\n/).slice(1);
  assert.equal(roofs.length, 32);
  assert.equal(questions.length, 10);
  assert.equal(answers.length, 10);
  assert.equal(new Set(questions.map(q => q[1])).size, 10);
  for (const args of [[], ["0"], ["-1", "50"], ["91", "1"], ["0", "0"], ["90", "101"], ["1a", "2"]]) {
    assert.throws(() => execFileSync(NETPLAY, ["--puzzle", ...args], { stdio: "ignore" }), { status: 2 });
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
  console.log("[ok] 32 fresh opening grids, 291200 throws in " + (Date.now() - start) + " ms");

  async function replay(grid, a, p, expected) {
    assert.equal(grid.rows[a][p], expected);
    await withServer(41969, ["--seed", String(grid.seed), "--vs-ai", "1", "--win-score", "1"], async join => {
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
  const port = 41975;
  // 1. RULES reflects live CLI settings, does not claim a seat, and never sends RULE unasked.
  await withServer(port, ["--seed", "3001", "--win-score", "2", "--turn-timeout", "45", "--seat-wait", "30"], async (join) => {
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
    await withServer(port, ["--seed", String(seed), "--vs-ai", "3"], async (join, srv) => {
      const spec = await join("");
      await spec.waitFor((l) => l === "HELLO qbarrage 1", `seed ${seed} spec HELLO`);
      spec.sendRaw("RULES\n");
      await spec.waitFor((l) => l === "RULE end", `seed ${seed} RULE end`);
      const parsed = parseRulesLines(spec.all);
      if (!rules) rules = parsed;
      else assert.deepEqual(parsed, rules, `RULES stayed consistent on seed ${seed}`);
      spec.sendRaw("WATCH\n");
      await spec.waitFor((l) => l === "SPEC", `seed ${seed} SPEC`);
      await playReference(port);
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

async function main() {
  await testPuzzles();
  // Each suite owns its port and server process, so they run side by side.
  const results = await Promise.allSettled([
    testPolicy(),
    testTurnGap(),
    testRulesAndReplay(),
    testArenaBench(),
    testLoopbackPolicyLive(),
    testProtocolAndFuzz(),
    testRealBotVsTelnetMatch(),
    testWatchersNeverPlay(),
    testSeatsStayReserved(),
    testExampleAgentVsServerAiAndKeepAlive(),
    testBlockedThrows(),
    testLogTrouble(),
    testRateLimitSparesThrows(),
    testAgentRetries(),
    testQuickWatcherIsNotSeated(),
    testFullHouse(),
    testKeepAliveQueue(),
    testMatchEndGoodbyes(),
    testMatchEndWatcher(),
    testNameLeavesWithPlayer(),
    testLongBurst(),
    testWebPageIsNotAPlayer(),
    testFloodIsClosed(),
    testAbsentPlayers(),
  ]);
  const failed = results.filter((r) => r.status === "rejected").map((r) => r.reason.message);
  if (failed.length > 0) throw new Error(failed.join("\n"));
  console.log("NETPLAY TESTS PASS (all suites green)");
}

main().catch((err) => {
  console.error("NETPLAY TESTS FAIL:", err.message);
  process.exit(1);
});
