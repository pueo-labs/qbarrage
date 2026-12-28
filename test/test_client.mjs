#!/usr/bin/env node
// Terminal client tests for NETPLAY.BAS (--join, --watch): a scripted local
// server sends good, rejected, fragmented and malformed records and checks
// what the client sends, shows and refuses. Loopback only.

import net from "node:net";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";

const NETPLAY = process.argv[2] && path.resolve(process.argv[2]);
if (!NETPLAY) {
  console.error("Usage: node test/test_client.mjs <path-to-netplay-binary>");
  process.exit(2);
}
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-client-"));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const check = (cond, label) => {
  if (!cond) throw new Error(label);
};

const SKYLINE = [
  "SEED 7", "ROUND 1", "SKY 0 200 120", "SKY 200 240 90", "SKY 440 200 150",
  "CRATER 300 89 12", "SKYEND", "POS 1 100 120", "POS 2 540 150", "WIND -12", "SCORE 0 0",
];
const SHOT = ["SHOT 1 45 60", "IMPACT 320 89 SKY", "CRATER 320 89 12"];

let caseNo = 0;
// Starts a one-connection server and a client, and drives them with fn.
async function session(label, clientArgs, fn, { mode = "--join", wrap } = {}) {
  const inputFile = path.join(dir, `in${++caseNo}.txt`);
  fs.writeFileSync(inputFile, "");
  const got = [];
  let sock;
  let connected;
  const ready = new Promise((r) => (connected = r));
  const server = net.createServer((s) => {
    sock = s;
    let buf = "";
    s.on("error", () => {});
    s.on("data", (d) => {
      buf += d.toString("latin1");
      const parts = buf.split("\n");
      buf = parts.pop();
      got.push(...parts);
    });
    connected();
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const args = [mode, `127.0.0.1:${server.address().port}`, ...clientArgs.map((a) => (a === "@input" ? inputFile : a))];
  const proc = wrap ? wrap(args) : spawn(NETPLAY, args, { stdio: ["ignore", "pipe", "pipe"] });
  let out = "";
  proc.stdout.on("data", (d) => (out += d.toString("latin1")));
  proc.stderr.on("data", (d) => (out += d.toString("latin1")));
  const exited = new Promise((r) => proc.on("exit", (code) => r(code)));
  const until = async (pred, what, ms = 6000) => {
    const end = Date.now() + ms;
    while (!pred()) {
      if (Date.now() > end) throw new Error(`timeout: ${what}\nsent: ${JSON.stringify(got)}\nshown: ${JSON.stringify(out.slice(-700))}`);
      await sleep(15);
    }
  };
  try {
    await until(() => sock, "client connects");
    await ready;
    await fn({
      send: (...lines) => sock.write(lines.map((l) => l + "\n").join(""), "latin1"),
      raw: (b) => sock.write(b, "latin1"),
      type: (line) => fs.appendFileSync(inputFile, line + "\n"),
      proc, got, until,
      out: () => out,
      shows: (text, ms) => until(() => out.includes(text), `screen shows ${JSON.stringify(text)}`, ms),
      gets: (line, count = 1) => until(() => got.filter((g) => g === line).length >= count, `server gets ${line} x${count}`),
      exit: () => Promise.race([exited, sleep(6000).then(() => { throw new Error(`client did not exit; shown: ${out.slice(-400)}`); })]),
    });
  } catch (err) {
    throw new Error(`${label}: ${err.message}`);
  } finally {
    proc.kill();
    sock?.destroy();
    server.close();
  }
}

async function normalDuel(color) {
  const label = color ? "duel, color" : "duel, plain";
  await session(label, ["--input", "@input", ...(color ? ["--ansi"] : [])], async (c) => {
    await c.gets("PLAY");
    c.send("HELLO qbarrage 1", "SEAT 1", ...SKYLINE, "TURN 1");
    await c.shows("SKYLINE (WIND=-12)");
    // MAP and RULES do not use up the turn
    c.type("map");
    await c.gets("MAP");
    c.send("INFO the map");
    await c.shows("the map");
    c.type("rules");
    await c.gets("RULES");
    c.send("RULE launch 8 14", "RULE end");
    await c.shows("RULE launch 8 14");
    // Illegal entries never leave this machine
    for (const bad of ["95 50", "45 0", "45", "45 5x", "FIRE 45 50 60"]) c.type(bad);
    await c.until(() => c.out().split("NOT SENT").length === 6, "five local rejections");
    // Chat arrives while the turn is open
    c.send("SAY 2 take your time");
    await c.shows("take your time");
    // The server may still refuse; the turn stays open and the retry counts
    c.type("45 50");
    await c.gets("FIRE 45 50");
    c.send("ERR try again");
    await c.shows("try again");
    c.type("45  60");
    await c.gets("FIRE 45 60");
    c.type("46 61"); // no verdict yet: must not go out
    await c.until(() => c.out().split("NOT SENT").length === 7, "second throw held back");
    c.send(...SHOT, "TURN 2");
    await c.until(() => c.out().split("SKYLINE (WIND").length === 3, "one redraw per committed shot");
    c.type("47 62"); // not our throw
    await c.until(() => c.out().split("NOT SENT").length === 8, "out-of-turn throw held back");
    c.send("BYE done");
    check((await c.exit()) === 0, "exit code after BYE");
    check(c.got.filter((g) => g.startsWith("FIRE")).length === 2, `throws sent: ${JSON.stringify(c.got)}`);
    if (color) {
      check(!c.out().includes("SKY 0 200"), "color mode hides structural records");
      // Windows colors its console directly; elsewhere only our two codes appear
      const codes = [...new Set(c.out().match(/\x1b[^m]*m?/g) ?? [])].sort().join();
      check(codes === (process.platform === "win32" ? "" : "\x1b[0m,\x1b[92m"), `only our own colors: ${JSON.stringify(codes)}`);
    } else {
      check(!c.out().includes("\x1b"), "plain mode prints no control sequences");
      check(c.out().includes("< SKY 0 200 120"), "plain mode logs records");
    }
  });
}

async function hostileText() {
  await session("hostile text", ["--input", "@input"], async (c) => {
    c.send("HELLO qbarrage 1", "SEAT 2", ...SKYLINE, "TURN 1", "SAY 1 \x1b[2J\x1b]0;x\x07boo", "INFO \x9b31m\x00z", "BYE \x1b[H");
    await c.exit();
    check(c.out().includes("SAY 1 ?[2J?]0;x?boo"), `chat shown as text: ${JSON.stringify(c.out().slice(-300))}`);
    check(!/[\x00-\x09\x0b\x0c\x0e-\x1f\x7f-\xff]/.test(c.out()), "no control bytes reach the screen");
  });
}

async function fragmented() {
  await session("byte by byte", ["--input", "@input"], async (c) => {
    for (const ch of ["HELLO qbarrage 1", "SEAT 1", ...SKYLINE, "TURN 1"].join("\r\n") + "\r\n") {
      c.raw(ch);
      if (ch === "\n") await sleep(20);
    }
    // A newline sent by the server does not mean the client has taken the turn.
    await c.shows("< TURN 1");
    c.type("50 70");
    await c.gets("FIRE 50 70");
  });
}

const START = ["HELLO qbarrage 1", "SEAT 1", ...SKYLINE, "TURN 1"];
const without = (prefix) => START.filter((l) => !l.startsWith(prefix));
const swap = (prefix, line) => START.map((l) => (l.startsWith(prefix) ? line : l));
const malformed = {
  "wrong greeting": ["HELLO other 9"],
  "unknown record": [...START, "LAUNCH 1"],
  "building off the edge": swap("SKY 440", "SKY 440 201 150"),
  "text in a number": swap("SKY 440", "SKY 440 2O0 150"),
  "too many fields": swap("SKY 440", "SKY 440 200 150 1"),
  "double space": swap("WIND", "WIND  5"),
  "wind out of range": swap("WIND", "WIND 61"),
  "huge number": swap("WIND", "WIND 99999999999999999999"),
  "seat 3": swap("SEAT", "SEAT 3"),
  "turn before the skyline": ["HELLO qbarrage 1", "SEAT 1", "TURN 1"],
  "turn without a position": without("POS 2"),
  "impact without a shot": [...START, "IMPACT 320 89 SKY"],
  "crater without a shot": [...START, "CRATER 320 89 12"],
  "crater somewhere else": [...START, SHOT[0], SHOT[1], "CRATER 321 89 12"],
  "turn inside a shot": [...START, SHOT[0], "TURN 2"],
  "unknown impact": [...START, SHOT[0], "IMPACT 320 89 MOON"],
  "121-byte line": [...START, "INFO " + "x".repeat(116)],
};

async function refuses(label, lines) {
  await session(label, ["--input", "@input"], async (c) => {
    c.send(...lines);
    check((await c.exit()) === 3, "exit code 3");
    check(c.out().includes("PROTOCOL ERROR"), "says why");
    const draws = c.out().split("SKYLINE (WIND").length - 1;
    const complete = lines.length > START.length;
    check(draws === (complete ? 1 : 0), `drew ${draws} skylines`);
  });
}

async function endlessLine() {
  await session("endless line", ["--input", "@input"], async (c) => {
    c.send("HELLO qbarrage 1");
    c.raw("INFO " + "x".repeat(400));
    check((await c.exit()) === 3, "exit code 3 without a line end");
  });
}

async function watcher() {
  await session("watcher", ["--input", "@input"], async (c) => {
    await c.gets("WATCH");
    c.send("HELLO qbarrage 1", "SPEC", ...SKYLINE, "TURN 1");
    c.type("45 50");
    await c.shows("NOT SENT: you are not seated");
    c.type("status");
    await c.gets("STATUS");
    c.send("BYE done");
    check((await c.exit()) === 0, "exit code");
  }, { mode: "--watch" });
}

// The star marks the point the server reported, also on a player, and the
// trail ends there. Columns stand for x = 10, 20, ... and rows for y = 0, 24, ...
async function landingMark() {
  const hit = (shot, x, y, what, r) => [`SHOT ${shot}`, `IMPACT ${x} ${y} ${what}`, ...(r ? [`CRATER ${x} ${y} 12`] : [])];
  const cases = [
    { shot: hit("1 45 87", 540, 158, "PLAYER 2", true), star: [53, 7] },
    { shot: hit("1 45 60", 358, 89, "SKY", true), star: [35, 4] },
    { shot: hit("1 30 95", 630, 80, "SKY", true), star: [61, 3] },
    { shot: hit("2 30 95", 2, 80, "SKY", true), star: [0, 3] },
    { shot: hit("2 45 100", -1, 40, "OFF", false), star: null },
  ];
  await session("landing mark", ["--input", "@input"], async (c) => {
    c.send(...START);
    let n = 1;
    await c.until(() => c.out().split("+--- SKYLINE").length === n + 1, "first map");
    for (const { shot, star } of cases) {
      c.send(...shot, "TURN 2");
      n++;
      await c.until(() => c.out().split("+--- SKYLINE").length === n + 1 && c.out().includes("< TURN 2", c.out().lastIndexOf("+--- SKYLINE")), "map after the throw");
      const rows = c.out().slice(c.out().lastIndexOf("+--- SKYLINE")).split(/\r?\n/).slice(1, 15).map((l) => l.slice(1, 63));
      check(rows.length === 14 && rows.every((r) => r.length === 62), "a complete map");
      const found = [];
      let dots = 0;
      rows.forEach((r, i) => [...r].forEach((ch, x) => {
        if (ch === "*") found.push([x, 13 - i]);
        if (ch === ".") dots++;
        if (star && ch === "." && shot[0].startsWith("SHOT 1")) check(x <= star[0], `trail stops at the landing point:\n${rows.join("\n")}`);
      }));
      check(JSON.stringify(found) === JSON.stringify(star ? [star] : []), `star at ${JSON.stringify(found)}, not ${JSON.stringify(star)}:\n${rows.join("\n")}`);
      check(dots > 0, "a trail is drawn");
    }
    c.send("BYE done");
    await c.exit();
  });
}

// A real terminal: the draft survives incoming lines and nothing blocks.
async function realTerminal() {
  if (process.platform === "win32") return "skipped on Windows (no terminal in this test)";
  const quote = (a) => `'${a.replace(/'/g, "'\\''")}'`;
  const wrap = (args) => {
    const cmd = [NETPLAY, ...args].map(quote).join(" ");
    const script = process.platform === "darwin" ? `script -q /dev/null ${cmd}` : `script -qefc ${quote(cmd)} /dev/null`;
    return spawn("sh", ["-c", `cat | ${script}`], { stdio: ["pipe", "pipe", "pipe"] });
  };
  await session("terminal", [], async (c) => {
    await c.gets("PLAY");
    c.send(...START);
    await c.shows("your throw");
    c.proc.stdin.write("45 5");
    await c.shows("> 45 5");
    c.send("SAY 2 are you there");
    await c.shows("are you there");
    await c.until(() => c.out().lastIndexOf("> 45 5") > c.out().indexOf("are you there"), "draft redrawn under the chat");
    c.proc.stdin.write("\x1b[A7\x7f5\r"); // arrow ignored, 7 erased
    await c.gets("FIRE 45 55");
    c.send(...SHOT, "TURN 2");
    await c.shows("their throw");
    c.proc.stdin.write("50 60\r");
    await c.shows("NOT SENT: not your throw yet");
    c.send("SHOT 2 45 60", "IMPACT -1 40 OFF", "TURN 1");
    await c.until(() => /your throw \(angle power\)> 50 60/.test(c.out()), "early throw kept as a draft");
    c.proc.stdin.write("\r");
    await c.gets("FIRE 50 60");
    c.send("BYE done");
    await c.shows("DISCONNECTED");
  }, { wrap });
  return "terminal draft, editing and early throw verified";
}

try {
  const jobs = [normalDuel(false), normalDuel(true), hostileText(), fragmented(), endlessLine(), watcher(), realTerminal(), landingMark()];
  const refusals = Object.entries(malformed);
  // A few at a time keeps small CI machines responsive
  const batches = [];
  for (let i = 0; i < 3; i++) {
    batches.push((async () => {
      const errors = [];
      while (refusals.length > 0) await refuses(...refusals.shift()).catch((e) => errors.push(e.message));
      if (errors.length > 0) throw new Error(errors.join("\n"));
    })());
  }
  const total = refusals.length + 3;
  const results = await Promise.allSettled([...jobs, ...batches]);
  const failed = results.filter((r) => r.status === "rejected").map((r) => r.reason.message);
  if (failed.length > 0) {
    console.error("CLIENT TESTS FAIL:\n" + failed.join("\n"));
    process.exitCode = 1;
  } else {
    console.log(`CLIENT TESTS PASS (duel plain and color, hostile text, fragments, watcher, landing mark, ${total + 1} refused streams; ${results[6].value})`);
  }
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
