#!/usr/bin/env node
// Reference protocol v1 TCP agent for qbarrage (docs/protocol.md).
// Zero external dependencies. Reconstructs skyline from SKY/CRATER lines
// and solves wind-compensated trajectories using docs/math.md Section 1.7.
//
// Usage: node tools/example-agent/agent.mjs [host] [port] [name]

import net from "node:net";

const HOST = process.argv[2] || "127.0.0.1";
const PORT = Number(process.argv[3] || 4000);
const AGENT_NAME = (process.argv[4] || "SOLVER-JS").slice(0, 16);

const SCRW = 640;
const SCRH = 400;
const GRAV = 200.0;
const VMAX = Math.sqrt(640.0 * GRAV);
const DT = 1.0 / 60.0;

const sky = new Uint8Array(SCRW * SCRH);
const pos = { 1: { x: 80, y: 120 }, 2: { x: 560, y: 120 } };
let seat = 0;
let wind = 0;
let turnCount = 0;
let pending = ""; // a throw the server has not answered yet
let tries = 0;

function clearSky() {
  sky.fill(0);
}

function addBuilding(bx, bw, bh) {
  for (let x = Math.max(0, bx); x < Math.min(SCRW, bx + bw); x++) {
    for (let y = 0; y < Math.min(SCRH, bh); y++) {
      sky[y * SCRW + x] = 1;
    }
  }
}

function carveCrater(xc, yc, r) {
  const r2 = r * r;
  for (let y = Math.max(0, yc - r); y <= Math.min(SCRH - 1, yc + r); y++) {
    const dy = y - yc;
    for (let x = Math.max(0, xc - r); x <= Math.min(SCRW - 1, xc + r); x++) {
      const dx = x - xc;
      if (dx * dx + dy * dy <= r2) sky[y * SCRW + x] = 0;
    }
  }
}

function solvePower(x0, y0, xt, yt, s, aw, angDeg) {
  const rad = (angDeg * Math.PI) / 180;
  const sn = Math.sin(rad);
  const cs = Math.cos(rad);
  const dx = s * (xt - x0);
  const dy = yt - y0;
  const aEff = s * aw;
  const num = dx * sn - dy * cs;
  const den = GRAV * cs + aEff * sn;
  if (num <= 0 || den <= 0) return -1;
  const t = Math.sqrt((2 * num) / den);
  const v = (dy + 0.5 * GRAV * t * t) / (t * sn);
  return (100 * v) / VMAX;
}

function arcClears(x0, y0, s, aw, angDeg, pwr, xt) {
  const v = (VMAX * pwr) / 100;
  const rad = (angDeg * Math.PI) / 180;
  for (let t = DT; t < 8.0; t += DT) {
    const x = x0 + s * v * Math.cos(rad) * t + 0.5 * aw * t * t;
    const y = y0 + v * Math.sin(rad) * t - 0.5 * GRAV * t * t;
    const ix = Math.round(x);
    const iy = Math.round(y);
    if (Math.abs(x - xt) < 10) return true;
    if (ix < 0 || ix >= SCRW || iy < 0) return false;
    if (iy < SCRH && sky[iy * SCRW + ix] > 0) return false;
  }
  return false;
}

function chooseShot() {
  const opp = 3 - seat;
  const s = seat === 1 ? 1 : -1;
  const x0 = pos[seat].x + s * 8;
  const y0 = pos[seat].y + 14;
  const xt = pos[opp].x;
  const yt = pos[opp].y + 8;

  let optA = 45;
  if (wind !== 0) {
    optA = (0.5 * Math.atan(-GRAV / (s * wind)) * 180) / Math.PI;
    if (optA < 15) optA += 90;
    if (optA > 75) optA = 75;
  }

  for (let off = 0; off <= 44; off += 2) {
    for (const dir of off === 0 ? [0] : [1, -1]) {
      const ang = Math.round(optA + dir * off);
      if (ang < 10 || ang > 86) continue;
      const pwr = solvePower(x0, y0, xt, yt, s, wind, ang);
      if (pwr >= 5 && pwr <= 100 && arcClears(x0, y0, s, wind, ang, pwr, xt)) {
        return { ang, pwr: Math.max(1, Math.min(100, Math.round(pwr))) };
      }
    }
  }
  // Fallback: blast through the tallest blocking building along a 55-deg arc
  const fb = solvePower(x0, y0, xt, yt, s, wind, 55);
  return { ang: 55, pwr: Math.max(10, Math.min(100, Math.round(fb > 0 ? fb : 65))) };
}

const sock = net.createConnection({ host: HOST, port: PORT }, () => {
  sock.write(`NAME ${AGENT_NAME}\n`);
});

// Text from the network never reaches the terminal as control characters
const plain = (s) => s.replace(/[^\x20-\x7e]/g, "?").slice(0, 200);

let buf = "";
sock.on("data", (chunk) => {
  buf += chunk.toString("latin1");
  while (true) {
    const idx = buf.indexOf("\n");
    if (idx < 0) break;
    const line = buf.slice(0, idx).replace(/\r$/, "");
    buf = buf.slice(idx + 1);
    handleLine(line);
  }
  if (buf.length > 4096) {
    console.error("[agent] the server sent a line that never ends");
    process.exit(1);
  }
});

sock.on("error", (err) => {
  console.error(`[agent] socket error: ${err.message}`);
  process.exit(1);
});

function handleLine(line) {
  const parts = line.split(" ");
  const cmd = parts[0];
  if (cmd === "SEAT") {
    seat = Number(parts[1]);
    console.log(`[agent] seated as player ${seat}`);
  } else if (cmd === "SEED") {
    clearSky();
    turnCount = 0;
  } else if (cmd === "SKY") {
    addBuilding(Number(parts[1]), Number(parts[2]), Number(parts[3]));
  } else if (cmd === "POS") {
    const n = Number(parts[1]);
    if (n === 1 || n === 2) pos[n] = { x: Number(parts[2]), y: Number(parts[3]) };
  } else if (cmd === "WIND") {
    wind = Number(parts[1]);
  } else if (cmd === "CRATER") {
    carveCrater(Number(parts[1]), Number(parts[2]), Number(parts[3]));
  } else if (cmd === "TURN" && Number(parts[1]) === seat) {
    turnCount++;
    const { ang, pwr } = chooseShot();
    console.log(`[agent] turn ${turnCount}: FIRE ${ang} ${pwr} (wind=${wind})`);
    pending = `FIRE ${ang} ${pwr}\n`;
    tries = 1;
    sock.write(pending);
  } else if (cmd === "TURN" || cmd === "SHOT") {
    pending = "";
  } else if (cmd === "ERR") {
    console.log(`[agent] server: ${plain(line)}`);
    // Without a retry, one refused throw would cost the whole turn
    if (pending && tries < 4) {
      const again = pending;
      setTimeout(() => {
        if (pending !== again || sock.destroyed) return;
        tries++;
        sock.write(again);
      }, 1100);
    }
  } else if (cmd === "SCORE") {
    console.log(`[agent] score ${plain(`${parts[1]} - ${parts[2]}`)}`);
  } else if (cmd === "BYE") {
    console.log(`[agent] server closed: ${plain(line)}`);
    sock.end();
  }
}
