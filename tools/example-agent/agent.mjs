#!/usr/bin/env node
// Reference protocol v1 TCP agent for qbarrage (docs/protocol.md).
// Zero external dependencies. Queries RULES from the server, reconstructs
// the skyline from SKY/CRATER lines, and solves wind-compensated trajectories
// using docs/math.md Section 1.7.
//
// Usage: node tools/example-agent/agent.mjs [host] [port] [name]

import net from "node:net";

const HOST = process.argv[2] || "127.0.0.1";
const PORT = Number(process.argv[3] || 4000);
const AGENT_NAME = (process.argv[4] || "SOLVER-JS").slice(0, 16);

const rules = {};
let rulesReady = false;
let queued = [];
let sky = null;
const pos = { 1: { x: 0, y: 0 }, 2: { x: 0, y: 0 } };
let seat = 0;
let wind = 0;
let turnCount = 0;
let lastAngle = null;
let pending = ""; // a throw the server has not answered yet
let tries = 0;

function clearSky() {
  sky.fill(0);
}

function addBuilding(bx, bw, bh) {
  for (let x = Math.max(0, bx); x < Math.min(rules.w, bx + bw); x++) {
    for (let y = 0; y < Math.min(rules.h, bh); y++) {
      sky[y * rules.w + x] = 1;
    }
  }
}

function carveCrater(xc, yc, r) {
  const r2 = r * r;
  for (let y = Math.max(0, yc - r); y <= Math.min(rules.h - 1, yc + r); y++) {
    const dy = y - yc;
    for (let x = Math.max(0, xc - r); x <= Math.min(rules.w - 1, xc + r); x++) {
      const dx = x - xc;
      if (dx * dx + dy * dy <= r2) sky[y * rules.w + x] = 0;
    }
  }
}

function parseRule(parts) {
  const key = parts[1];
  const nums = parts.slice(2).map(Number);
  if (key === "grid" && nums.length >= 2) {
    rules.w = nums[0];
    rules.h = nums[1];
  } else if (key === "launch" && nums.length >= 2) {
    rules.launchDx = nums[0];
    rules.launchDy = nums[1];
  } else if (key === "box" && nums.length >= 3) {
    rules.boxHalfW = nums[0];
    rules.boxYMin = nums[1];
    rules.boxYMax = nums[2];
  } else if (key === "splash" && nums.length >= 3) {
    rules.splashR = nums[0];
    rules.splashDx = nums[1];
    rules.splashDy = nums[2];
  } else if (key === "physics" && nums.length >= 3) {
    rules.grav = nums[0];
    rules.vmax = nums[1];
    rules.dt = 1 / nums[2];
  } else if (key === "flight" && nums.length >= 1) {
    rules.flightMax = nums[0];
  } else if (key === "crater" && nums.length >= 1) {
    rules.craterR = nums[0];
  } else if (key === "wind" && nums.length >= 1) {
    rules.maxWind = nums[0];
  } else if (key === "winscore" && nums.length >= 1) {
    rules.winScore = nums[0];
  } else if (key === "turntimeout" && nums.length >= 1) {
    rules.turnTimeout = nums[0];
  } else if (key === "end") {
    const required = [
      "w", "h", "launchDx", "launchDy", "boxHalfW", "boxYMin", "boxYMax",
      "splashR", "splashDx", "splashDy", "grav", "vmax", "dt", "flightMax",
    ];
    if (required.some((k) => !Number.isFinite(rules[k])) || rules.w <= 0 || rules.h <= 0 || rules.grav <= 0 || rules.vmax <= 0 || rules.dt <= 0) {
      console.error("[agent] incomplete or invalid RULES reply from server");
      process.exit(1);
    }
    sky = new Uint8Array(rules.w * rules.h);
    rulesReady = true;
    sock.write(`NAME ${AGENT_NAME}\n`);
    const replay = queued;
    queued = [];
    for (const qLine of replay) handleLine(qLine);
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
  const den = rules.grav * cs + aEff * sn;
  if (num <= 0 || den <= 0) return -1;
  const t = Math.sqrt((2 * num) / den);
  const v = (dy + 0.5 * rules.grav * t * t) / (t * sn);
  return (100 * v) / rules.vmax;
}

// Match SimThrow at integer power. Zero means a direct hit or splash,
// a positive distance ranks a crater and Infinity rejects self-hits and OFF.
function missDistance(x0, y0, s, aw, angDeg, pwr, oppPos, xt, yt) {
  const v = (rules.vmax * pwr) / 100;
  const rad = (angDeg * Math.PI) / 180;
  const self = pos[seat];
  const selfSx = self.x + rules.splashDx;
  const selfSy = self.y + rules.splashDy;
  const splashR2 = rules.splashR * rules.splashR;
  let ix = Math.floor(x0 + 0.5);
  let iy = Math.floor(y0 + 0.5);
  let t = 0;
  while (t < rules.flightMax) {
    t += rules.dt;
    const x = x0 + s * v * Math.cos(rad) * t + 0.5 * aw * t * t;
    const y = y0 + v * Math.sin(rad) * t - 0.5 * rules.grav * t * t;
    const tx = Math.floor(x + 0.5), ty = Math.floor(y + 0.5);
    const dx = Math.abs(tx - ix), dy = Math.abs(ty - iy);
    const sx = tx > ix ? 1 : -1, sy = ty > iy ? 1 : -1;
    // Bound the walk even if an invalid position or wind arrives over TCP.
    const steps = dx + dy;
    if (!Number.isSafeInteger(steps) || steps > 64) return Infinity;
    const tDX = dx === 0 ? 1e9 : 1 / dx;
    const tDY = dy === 0 ? 1e9 : 1 / dy;
    let nextX = 0.5 * tDX, nextY = 0.5 * tDY;
    for (let i = 0; i < steps; i++) {
      if (nextX < nextY) {
        ix += sx;
        nextX += tDX;
      } else {
        iy += sy;
        nextY += tDY;
      }
      if (ix < 0 || ix >= rules.w || iy < 0) return Infinity;
      if (iy >= rules.h) continue;
      if (
        ix >= self.x - rules.boxHalfW && ix <= self.x + rules.boxHalfW &&
        iy >= self.y + rules.boxYMin && iy <= self.y + rules.boxYMax
      ) return Infinity;
      if (
        ix >= oppPos.x - rules.boxHalfW && ix <= oppPos.x + rules.boxHalfW &&
        iy >= oppPos.y + rules.boxYMin && iy <= oppPos.y + rules.boxYMax
      ) return 0;
      if (sky[iy * rules.w + ix] > 0) {
        const sdx = ix - selfSx, sdy = iy - selfSy;
        if (sdx * sdx + sdy * sdy <= splashR2) return Infinity;
        const odx = ix - xt, ody = iy - yt;
        if (odx * odx + ody * ody <= splashR2) return 0;
        return Math.max(0, Math.hypot(odx, ody) - rules.splashR);
      }
    }
  }
  return Infinity;
}

function chooseShot() {
  const opp = 3 - seat;
  const oppPos = pos[opp];
  const s = seat === 1 ? 1 : -1;
  const x0 = pos[seat].x + s * rules.launchDx;
  const y0 = pos[seat].y + rules.launchDy;
  const xt = oppPos.x + rules.splashDx;
  const yt = oppPos.y + rules.splashDy;

  let optA = 45;
  if (wind !== 0) {
    optA = (0.5 * Math.atan(-rules.grav / (s * wind)) * 180) / Math.PI;
    if (optA < 15) optA += 90;
    if (optA > 75) optA = 75;
  }

  // Rank blocked paths by how close their craters would be to the target.
  // Skip the previous angle so a capped throw cannot drill one spot forever.
  let best = null;
  let nearest = Infinity;
  const minAngle = 10, maxAngle = 86;
  for (let off = 0; off <= maxAngle - minAngle; off++) {
    for (const dir of off === 0 ? [0] : [1, -1]) {
      const ang = Math.round(optA + dir * off);
      if (ang === lastAngle || ang < minAngle || ang > maxAngle) continue;
      const solved = solvePower(x0, y0, xt, yt, s, wind, ang);
      const pwr = solved > 0 ? Math.max(1, Math.min(100, Math.round(solved))) : 100;
      const miss = missDistance(x0, y0, s, wind, ang, pwr, oppPos, xt, yt);
      if (miss === 0) return { ang, pwr };
      // Prefer digging along an arc that could reach the target. The
      // penalty exceeds every possible in-bounds distance.
      const rank = solved > 0 && solved <= 100 ? miss : miss + rules.w + rules.h;
      if (rank < nearest) {
        nearest = rank;
        best = { ang, pwr };
      }
    }
  }
  if (best) return best;
  // Nothing safe to dig. Cycle through full-power arcs without repeating.
  let ang = 30 + (turnCount * 13) % 53;
  if (ang === lastAngle) ang = ang === 82 ? 30 : ang + 1;
  return { ang, pwr: 100 };
}

const sock = net.createConnection({ host: HOST, port: PORT }, () => {
  sock.write("RULES\n");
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
  if (cmd === "RULE") {
    parseRule(parts);
    return;
  }
  if (!rulesReady) {
    if (cmd === "BYE") {
      console.log(`[agent] server closed: ${plain(line)}`);
      sock.end();
    } else if (cmd === "ERR") {
      console.error(`[agent] server rejected RULES: ${plain(line)}`);
      process.exit(1);
    } else if (cmd !== "HELLO" && cmd !== "INFO") {
      queued.push(line);
    }
    return;
  }
  if (cmd === "SEAT") {
    seat = Number(parts[1]);
    pending = "";
    console.log(`[agent] seated as player ${seat}`);
  } else if (cmd === "SEED") {
    clearSky();
    turnCount = 0;
    lastAngle = null;
    pending = "";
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
    if (cmd === "SHOT" && Number(parts[1]) === seat) lastAngle = Number(parts[2]);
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
  } else if (cmd === "RESULT" && (parts[1] === "arena" || parts[1] === "verdict" || parts[1] === "ref" || parts[1] === "stop")) {
    console.log(`[agent] ${plain(line)}`);
  } else if (cmd === "BYE") {
    console.log(`[agent] server closed: ${plain(line)}`);
    sock.end();
  }
}
