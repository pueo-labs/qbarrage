#!/usr/bin/env node
// Automated end-to-end TCP protocol, fragmentation, Telnet IAC, spectator,
// malformed-input, policy, and bot-match test suite for NETPLAY.BAS.

import net from "node:net";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn, execFileSync } from "node:child_process";

const NETPLAY = process.argv[2];
if (!NETPLAY) {
  console.error("Usage: node test/test_netplay.mjs <path-to-netplay-binary>");
  process.exit(2);
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

class LineClient {
  constructor(port) {
    this.port = port;
    this.lines = [];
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

    // Live ASCII MAP and STATUS commands
    c1.sendRaw("MAP\n");
    await c1.waitFor((l) => l.includes("QBARRAGE SKYLINE"), "MAP header");
    c1.sendRaw("STATUS\n");
    await c1.waitFor((l) => l.startsWith("INFO STATUS ROUND=1 TURN=P1 "), "STATUS info");

    // Chat and NAME
    c1.sendRaw("NAME Alice\n");
    await c2.waitFor((l) => l === "INFO P1 IS Alice", "NAME broadcast");
    c1.sendRaw("SAY hello rooftop\n");
    await c2.waitFor((l) => l === "SAY 1 hello rooftop", "SAY broadcast");

    // Malformed lines -> ERR and server stays alive
    const badInputs = [
      ["BOGUS 123\n", "unknown cmd"],
      ["FIRE 95 50\n", "angle > 90"],
      ["FIRE 45 0\n", "power < 1"],
      ["FIRE abc 50\n", "non-int fire"],
      ["SAY " + "A".repeat(130) + "\n", ">120 byte line"],
      ["SAY hi\x07there\n", "non-printable BEL char"],
      ["SAY \x1b[31mred\n", "ANSI escape injection"],
      ["NAME a\x00b\n", "NUL byte injection"],
    ];
    for (const [payload, label] of badInputs) {
      c1.sendRaw(payload);
      await c1.waitFor((l) => l.startsWith("ERR "), `ERR on ${label}`);
    }
    // Out-of-turn fire from seat 2
    c2.sendRaw("FIRE 45 50\n");
    await c2.waitFor((l) => l.startsWith("ERR "), "ERR on out-of-turn fire");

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

    await human.waitFor((l) => l === "SKYEND", "match SKYEND");
    let finished = false;
    let turns = 0;
    while (!finished && turns < 20) {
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
    if (!finished) {
      await human.waitFor((l) => l.startsWith("BYE "), "final BYE", 6000);
    }
    console.log(`[ok] full TCP match (telnet client vs BASIC --bot client) completed cleanly in ${turns} player turns`);
  } finally {
    human.close();
    if (botProc) botProc.kill();
    srv.proc.kill();
  }
}

async function testExampleAgentVsServerAiAndKeepAlive() {
  const port = 41994;
  const logFile = path.join(os.tmpdir(), `qbarrage-test-${Date.now()}.log`);
  const srv = await startServer([
    "--serve", String(port),
    "--seed", "1337",
    "--win-score", "1",
    "--vs-ai", "2",
    "--keep-alive",
    "--log", logFile,
  ]);
  try {
    // Match 1: reference Node agent vs built-in server AI
    await new Promise((resolve, reject) => {
      const ag = spawn(process.execPath, ["tools/example-agent/agent.mjs", "127.0.0.1", String(port), "REF-AGENT"], {
        stdio: ["ignore", "pipe", "pipe"],
      });
      let out = "";
      ag.stdout.on("data", (d) => (out += d.toString()));
      ag.stderr.on("data", (d) => (out += d.toString()));
      const t = setTimeout(() => {
        ag.kill();
        reject(new Error(`Reference agent timed out: ${out}`));
      }, 15000);
      ag.on("exit", (code) => {
        clearTimeout(t);
        if (code !== 0 || !out.includes("server closed: BYE")) {
          reject(new Error(`Reference agent failed (${code}): ${out}`));
        } else {
          resolve();
        }
      });
    });

    // Verify keep-alive reset server for Match 2 by connecting a fresh client
    await sleep(400);
    const c = new LineClient(port);
    try {
      await c.connect();
      await c.waitFor((l) => l === "HELLO qbarrage 1", "keep-alive match 2 HELLO");
      await c.waitFor((l) => l === "SEAT 1", "keep-alive match 2 SEAT 1");
      c.sendRaw("QUIT\n");
    } finally {
      c.close();
    }

    // Verify server --log wrote match events
    const logTxt = fs.readFileSync(logFile, "utf8");
    if (!logTxt.includes("ROUND 1") || !logTxt.includes("SHOT ") || !logTxt.includes("SCORE ")) {
      throw new Error(`Server replay log incomplete: ${logTxt}`);
    }
    console.log("[ok] reference JS agent vs --vs-ai, --keep-alive reset, and --log transcript passed");
  } finally {
    srv.proc.kill();
    try { fs.unlinkSync(logFile); } catch {}
  }
}

async function testArenaBench() {
  const out = execFileSync(NETPLAY, ["--bench", "8", "--t1", "2", "--t2", "3", "--seed", "42424"], {
    encoding: "utf8",
  }).trim();
  if (!out.includes("BENCHMARK COMPLETE") || !out.includes("ROUNDS=8")) {
    throw new Error(`Arena benchmark failed: ${out}`);
  }
  console.log(`[ok] ${out.split(/\r?\n/)[1]}`);
}

async function main() {
  // Each suite owns its port and server process, so they run side by side.
  const results = await Promise.allSettled([
    testPolicy(),
    testArenaBench(),
    testLoopbackPolicyLive(),
    testProtocolAndFuzz(),
    testRealBotVsTelnetMatch(),
    testExampleAgentVsServerAiAndKeepAlive(),
  ]);
  const failed = results.filter((r) => r.status === "rejected").map((r) => r.reason.message);
  if (failed.length > 0) throw new Error(failed.join("\n"));
  console.log("NETPLAY TESTS PASS (all suites green)");
}

main().catch((err) => {
  console.error("NETPLAY TESTS FAIL:", err.message);
  process.exit(1);
});
