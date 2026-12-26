#!/usr/bin/env node
// Tooling: Magazine listing typesetter for qbarrage.
// Computes docs/math.md Part 2 proof codes, emits plain-text magazine
// listings, .chk sheets, and an interactive printable HTML issue, and
// cross-verifies every line against the compiled BASIC PROOF.BAS binary.

import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { recoveryGuide } from "./guide.mjs";
import { STEPS, TOUR, PARTS, edits, applyEdits, say, question } from "./steps.mjs";

const ROOT = path.resolve(
  path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1")),
  "..",
  ".."
);
const LISTING_DIR = path.join(ROOT, "listing");
const TARGETS = ["STARTER.BAS", "PROOF.BAS", "QBARRAGE.BAS"];
// One-line experiments printed after the starter. Line numbers are looked up,
// and the build stops if a line no longer reads as printed.
const EXPERIMENTS = [
  ["GRAVITY = 200", "GRAVITY = 80", "Before you run it: will the same throw land nearer or farther? By how much? (On level ground the distance grows by 200 / 80.)"],
  ["GUST = 40", "GUST = 0", "No wind. Find the angle that needs the least power to cross the city."],
  ["BLAST = 14", "BLAST = 40", "Bigger holes. Who does this help, and why must you be careful near your own roof?"],
  ["ink = _RGB32(56, 248, 110)", "ink = _RGB32(255, 178, 18)", "An amber monitor. Which other lines need a new color to match?"],
  ["who = 3 - who", "IF loser = 0 THEN who = 3 - who", "Now whoever ended a round also starts the next one. Is that fair?"],
];
const PAGE_LEN = 55; // printed lines per page; PROOF.BAS uses the same number

function isWordChar(code) {
  return (
    (code >= 65 && code <= 90) ||
    (code >= 48 && code <= 57) ||
    code === 36 || code === 37 || code === 38 || code === 33 || code === 35 ||
    code === 95 || code === 46
  );
}

function normalizeLine(raw) {
  let out = "";
  let inQ = false;
  let pend = false;
  let lastA = 0;
  for (let i = 0; i < raw.length; i++) {
    const ch = raw[i];
    let a = ch.charCodeAt(0);
    if (a === 34) {
      inQ = !inQ;
      pend = false;
      out += ch;
      lastA = a;
    } else if (inQ) {
      out += ch;
      lastA = a;
    } else if (a === 32 || a === 9) {
      pend = true;
    } else {
      if (a >= 97 && a <= 122) a -= 32;
      if (pend && out.length > 0 && isWordChar(lastA) && isWordChar(a)) {
        out += " ";
      }
      pend = false;
      out += String.fromCharCode(a);
      lastA = a;
    }
  }
  return out;
}

function hex2(v) {
  return v.toString(16).toUpperCase().padStart(2, "0");
}

function hex1(v) {
  return (v % 16).toString(16).toUpperCase();
}

function analyzeProgram(filePath) {
  const rawText = fs.readFileSync(filePath, "utf8");
  const lines = rawText.replace(/\r\n/g, "\n").replace(/\r/g, "\n").split("\n");
  if (lines.length > 0 && lines[lines.length - 1] === "") {
    lines.pop();
  }
  let s1 = 0;
  let s2 = 0;
  const rows = [];
  for (let idx = 0; idx < lines.length; idx++) {
    const raw = lines[idx];
    if (raw.length > 72) {
      throw new Error(`${path.basename(filePath)}:${idx + 1} exceeds 72 chars (${raw.length})`);
    }
    const norm = normalizeLine(raw);
    let c = 0;
    for (let i = 0; i < norm.length; i++) {
      c = (c + (i + 1) * norm.charCodeAt(i)) % 251;
    }
    const code = hex2(c) + hex1(norm.length % 16);
    s1 = (s1 + c) % 251;
    s2 = (s2 + s1) % 251;
    rows.push({ lineNo: idx + 1, raw, c, code, s1, s2 });
  }
  return {
    name: path.basename(filePath),
    rows,
    s1: hex2(s1),
    s2: hex2(s2),
    lineCount: rows.length,
  };
}

function formatTextListing(prog) {
  const out = [];
  const rule = "=".repeat(86);
  out.push(rule);
  out.push(`QBARRAGE MAGAZINE TYPE-IN LISTING :: ${prog.name}`);
  out.push(`LINES: ${prog.lineCount}   PROGRAM CODE: S1=${prog.s1}  S2=${prog.s2}`);
  out.push(rule);
  for (let i = 0; i < prog.rows.length; i++) {
    const r = prog.rows[i];
    if (i > 0 && i % PAGE_LEN === 0) {
      const prev = prog.rows[i - 1];
      out.push("-".repeat(86));
      out.push(`  PAGE ${i / PAGE_LEN} CHECKPOINT @ LINE ${prev.lineNo}: S1=${hex2(prev.s1)} S2=${hex2(prev.s2)}`);
      out.push("-".repeat(86));
    }
    const num = String(r.lineNo).padStart(4, " ");
    const src = r.raw.padEnd(72, " ");
    out.push(`${num} | ${src} | ${r.code}`);
  }
  out.push(rule);
  out.push(`END OF ${prog.name} :: LINES=${prog.lineCount}  S1=${prog.s1}  S2=${prog.s2}`);
  out.push(rule);
  return out.join("\n") + "\n";
}

function formatChkSheet(prog) {
  const out = prog.rows.map((r) => `${r.lineNo} ${r.code}`);
  out.push(`PROG ${prog.s1} ${prog.s2} ${prog.lineCount}`);
  return out.join("\n") + "\n";
}

function escHtml(s) {
  return s
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function experimentsHtml(prog) {
  const items = EXPERIMENTS.map(([from, to, ask]) => {
    const at = prog.rows.filter((r) => r.raw.includes(from));
    if (at.length !== 1) throw new Error(`experiment text ${from} is on ${at.length} lines of ${prog.name}`);
    if (at[0].raw.replace(from, to).length > 72) throw new Error(`experiment ${to} is too wide`);
    return `<li>Line ${at[0].lineNo}: change <code>${escHtml(from)}</code> to <code>${escHtml(to)}</code>. ${escHtml(ask)}</li>`;
  }).join("\n        ");
  return `
    <div class="card">
      <strong>CHANGE ONE LINE.</strong> Guess what will happen, run it, then put the line back.
      <ol>
        ${items}
      </ol>
      <strong>YOUR TURN.</strong> Save a copy as <code>MYGAME.BAS</code> before you go on. The next pages make it grow, a few lines at a time.
    </div>`;
}

const typed = (rows) =>
  rows
    .map((r) => `<span class="ln">${String(r.lineNo).padStart(4, " ")}</span> <span class="src">${escHtml(r.raw.padEnd(72, " "))}</span> <span class="chk">${r.code}</span>`)
    .join("\n");

// What to change to get from one program to the next, checked by doing it
function stepEdits(prev, step) {
  const lines = (p) => p.rows.map((r) => r.raw);
  const list = edits(lines(prev), lines(step));
  if (applyEdits(lines(prev), list).join("\n") !== lines(step).join("\n")) throw new Error(`printed changes do not give ${step.name}`);
  return list.map((e) => ({ ...e, rows: step.rows.slice(e.at, e.at + e.add.length) }));
}

function stepsHtml(starter, steps) {
  let prev = starter;
  const cards = steps.map((p, i) => {
    const s = STEPS[i];
    const list = stepEdits(prev, p);
    prev = p;
    const count = list.reduce((n, e) => n + e.add.length, 0);
    const body = list
      .map((e) => `<div class="edit"><p class="page-head">${say(e)}</p>${e.rows.length ? `<pre class="listing">${typed(e.rows)}</pre>` : ""}</div>`)
      .join("\n");
    return `
    <div class="step" id="step-${i + 1}">
      <h3>ADD-ON ${i + 1}: ${escHtml(s.title.toUpperCase())}</h3>
      <p>${s.intro} <em>${count} lines to type.</em></p>
      ${body}
      <p class="page-foot">CHECK: ${p.lineCount} LINES, S1=${p.s1} S2=${p.s2}</p>
      <p><strong>THE IDEA.</strong> ${s.idea}</p>
      <ul>${s.tries.map((t) => `<li>${question(t, p.rows.map((r) => r.raw))}</li>`).join("")}</ul>
    </div>`;
  });
  return `
  <section class="listing-section" id="steps">
    <h2>Make it grow: four add-ons for STARTER.BAS</h2>
    <p>Do them in order, each on top of the last. After each one you have a complete game: play it before you go on. Work from the top of the list down, and the line numbers in your editor match the ones printed here. If your changes from the last page are still in, put those lines back first.</p>
    <p>To check your typing, open this magazine in a browser, paste your file into its proofreader and pick the add-on. Or run <code>proof MYGAME.BAS</code> and compare the codes at the right and the CHECK line; <code>proof</code> is Listing 2, and it is in the download with finished copies of all four add-ons.</p>
    ${cards.join("\n")}
  </section>`;
}

function mapHtml(big) {
  const marks = big.rows.map((r) => ({ r, m: r.raw.match(/^' === PART (\d+):/) })).filter((x) => x.m);
  if (marks.length !== Object.keys(PARTS).length) throw new Error("PARTS does not match the parts of the listing");
  const where = (a, b) => `${a}-${b}</td><td>${Math.ceil(a / PAGE_LEN)}-${Math.ceil(b / PAGE_LEN)}`;
  const parts = marks.map(({ r, m }, i) => {
    const end = i + 1 < marks.length ? marks[i + 1].r.lineNo - 1 : big.lineCount;
    return `<tr><td>Part ${m[1]}</td><td>${where(r.lineNo, end)}</td><td>${PARTS[m[1]]}</td></tr>`;
  });
  const tour = TOUR.map(([small, name, better]) => {
    const at = big.rows.filter((r) => new RegExp(`^(SUB|FUNCTION) ${name}( |$)`).test(r.raw));
    if (at.length !== 1) throw new Error(`tour: ${name} is defined ${at.length} times`);
    return `<tr><td>${escHtml(small)}</td><td><code>${escHtml(name)}</code></td><td>${at[0].lineNo}</td><td>${escHtml(better)}</td></tr>`;
  });
  return `
    <div class="card map">
      <strong>MAP OF THIS LISTING.</strong> You do not have to type it to enjoy it. Start with the part you are curious about.
      <table>
        <tr><th></th><th>Lines</th><th>Pages</th><th></th></tr>
        <tr><td>Main loop</td><td>${where(1, marks[0].r.lineNo - 1)}</td><td>names, then the loop that runs 60 times a second</td></tr>
        ${parts.join("\n        ")}
      </table>
      <strong>YOU KNOW THIS ALREADY.</strong> Six routines, first small and then full size:
      <table>
        <tr><th>In the starter</th><th>Here</th><th>Line</th><th>What it does more</th></tr>
        ${tour.join("\n        ")}
      </table>
    </div>`;
}

function buildHtmlMagazine(progs, steps) {
  const tocItems = progs
    .map(
      (p, idx) =>
        `<li><a href="#listing-${idx + 1}">Listing ${idx + 1}: ${escHtml(p.name)}</a> ` +
        `(${p.lineCount} lines, S1=<code>${p.s1}</code>, S2=<code>${p.s2}</code>)</li>` +
        (p.name === "STARTER.BAS" ? `\n      <li><a href="#steps">Make it grow</a>: four add-ons for the starter</li>` : "")
    )
    .join("\n      ");

  const sections = progs
    .map((p, idx) => {
      const pageCount = Math.ceil(p.lineCount / PAGE_LEN);
      const pagesHtml = Array.from({ length: pageCount }, (_, pg) => {
        const rows = p.rows.slice(pg * PAGE_LEN, (pg + 1) * PAGE_LEN);
        const last = rows[rows.length - 1];
        const body = typed(rows);
        const head = `${escHtml(p.name)} page ${pg + 1} of ${pageCount}, lines ${rows[0].lineNo}-${last.lineNo}`;
        const foot =
          rows.length === PAGE_LEN
            ? `PAGE ${pg + 1} CHECKPOINT @ LINE ${last.lineNo}: S1=${hex2(last.s1)} S2=${hex2(last.s2)}`
            : `END @ LINE ${last.lineNo}: S1=${p.s1} S2=${p.s2}`;
        return `<div class="page${pg + 1 === pageCount ? " last" : ""}"><p class="page-head">${head}</p><pre class="listing">${body}</pre><p class="page-foot">${foot}</p></div>`;
      }).join("\n");
      return `
  <section class="listing-section" id="listing-${idx + 1}">
    <h2>Listing ${idx + 1}: ${escHtml(p.name)}</h2>
    <p class="meta">Lines: <strong>${p.lineCount}</strong> | Program Checksum: <strong>S1=${p.s1} S2=${p.s2}</strong> | Max width: 72 columns</p>
    ${p.name === "QBARRAGE.BAS" ? mapHtml(p) : ""}
    ${pagesHtml}
    <div class="card">
      <strong>PROGRAM CHECKSUM CARD (${escHtml(p.name)}):</strong>
      S1 = <code>${p.s1}</code> | S2 = <code>${p.s2}</code> | LINES = <code>${p.lineCount}</code>
    </div>${p.name === "STARTER.BAS" ? experimentsHtml(p) : ""}
  </section>${p.name === "STARTER.BAS" ? stepsHtml(p, steps) : ""}`;
    })
    .join("\n");

  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'">
<title>QBARRAGE Issue #01 - Type-In Listing Edition</title>
<style>
  :root { --bg: #030a05; --panel: #051309; --codebg: #020804; --fg: #36f56c; --mid: #1a8f40; --dim: #0d3d1c; --hi: #b5ffc8; }
  body.amber { --bg: #0a0601; --panel: #140c02; --codebg: #080400; --fg: #ffb010; --mid: #9e6208; --dim: #402604; --hi: #ffe28a; }
  body.paper { --bg: #ffffff; --panel: #f6f6f4; --codebg: #fafafa; --fg: #111111; --mid: #444444; --dim: #cccccc; --hi: #000000; }
  body { background: var(--bg); color: var(--fg); font-family: "Courier New", Consolas, monospace; margin: 24px auto; max-width: 980px; line-height: 1.35; padding: 0 14px; }
  a { color: var(--hi); }
  header { border: 2px solid var(--fg); padding: 18px 22px; margin-bottom: 20px; background: var(--panel); }
  h1 { margin: 0 0 6px 0; letter-spacing: 5px; color: var(--hi); }
  h2 { border-bottom: 1px solid var(--mid); padding-bottom: 4px; color: var(--hi); }
  h3 { margin-top: 0; color: var(--hi); }
  .lead { color: var(--hi); margin: 4px 0 0 0; }
  .toolbar { display: flex; gap: 8px; flex-wrap: wrap; margin: 12px 0 18px 0; }
  .toolbar button { background: var(--panel); color: var(--fg); border: 1px solid var(--fg); padding: 6px 12px; font-family: inherit; cursor: pointer; }
  .toolbar button:hover { background: var(--dim); color: var(--hi); }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(290px, 1fr)); gap: 14px; margin-bottom: 20px; }
  .sidebar { border: 1px solid var(--mid); padding: 14px 18px; background: var(--panel); }
  .proof-box input { width: 100%; box-sizing: border-box; background: var(--codebg); color: var(--hi); border: 1px solid var(--fg); padding: 8px; font-family: inherit; font-size: 13px; }
  .proof-out { margin-top: 8px; font-size: 13px; }
  pre.banner { margin: 10px 0 0 0; font-size: 11px; line-height: 1.15; color: var(--mid); overflow-x: auto; }
  pre.listing { font-size: 12px; overflow-x: auto; border: 1px solid var(--dim); padding: 12px; background: var(--codebg); }
  .ln { color: var(--mid); user-select: none; }
  .chk { color: var(--hi); font-weight: bold; }
  .card { border: 1px dashed var(--fg); padding: 10px 14px; margin: 12px 0 28px 0; background: var(--panel); }
  .page-head, .page-foot { margin: 4px 0; font-size: 12px; color: var(--hi); }
  .page-foot { margin-bottom: 18px; font-weight: bold; }
  #fullOut { white-space: pre-wrap; }
  .listing-section { page-break-before: always; }
  .step { border-top: 1px solid var(--mid); padding-top: 12px; margin-bottom: 24px; }
  .edit pre.listing { margin: 2px 0 10px 0; padding: 6px 12px; }
  .map table { border-collapse: collapse; margin: 8px 0 14px 0; font-size: 13px; }
  .map td, .map th { text-align: left; padding: 2px 12px 2px 0; vertical-align: top; }
  @media print {
    body, body.amber, body.paper { background: #fff; color: #000; max-width: none; margin: 10mm; font-size: 9.5pt; }
    header, .sidebar, pre.listing, .card { background: #fff; color: #000; border-color: #000; }
    h1, h2, h3, .lead, .chk, a { color: #000; }
    .ln { color: #555; }
    .toolbar, .proof-box { display: none; }
    .page { break-after: page; }
    .page.last { break-after: auto; }
    .card { break-inside: avoid; }
    .edit, .map { break-inside: avoid; }
    .step + .step { break-before: page; }
    .map { break-after: page; }
    .map table { font-size: 8.5pt; }
    .page-head, .page-foot { color: #000; }
    pre.listing { font-size: 8.5pt; line-height: 1.2; overflow: visible; }
  }
</style>
</head>
<body>
  <header>
    <h1>Q B A R R A G E</h1>
    <p class="lead">ISSUE #01 :: TYPE-IN MAGAZINE EDITION FOR QB64 PHOENIX EDITION (v4.8.1)</p>
    <p>Two rival sysops. Two rooftops. One night skyline, and a crate of dead floppies.</p>
    <pre class="banner">          |                          *                          |
     [1]  |        .  .  .       (o)                            |  [2]
    ===== |      .        .            _____                    | =====
    |:: | |___  .   ____   .   ___    | : : |   ____    ___     | | ::|
    |:: |_|:: |_|__|::::|__|__|:::|___| : : |__|::::|__|:::|____| | ::|</pre>
  </header>

  <div class="toolbar">
    <button type="button" onclick="document.body.className=''">P1 Green</button>
    <button type="button" onclick="document.body.className='amber'">P3 Amber</button>
    <button type="button" onclick="document.body.className='paper'">Paper Preview</button>
    <button type="button" onclick="window.print()">Print Edition</button>
  </div>

  <div class="grid">
    <div class="sidebar">
      <h3>TABLE OF CONTENTS</h3>
      <ul>
      ${tocItems}
      </ul>
      <p>Compile: <code>qb64pe -x QBARRAGE.BAS -o qbarrage</code></p>
    </div>

    <div class="sidebar">
      <h3>PHYSICS &amp; PROOF FORMULAS</h3>
      <p><code>x(t) = x0 + s*v*cos(a)*t + 0.5*aw*t^2</code><br>
      <code>y(t) = y0 + v*sin(a)*t - 0.5*g*t^2</code><br>
      <code>g = 200 px/s^2, vmax = sqrt(640*g)</code><br>
      <code>tan(2*a_opt) = -g / (s*aw)</code><br>
      <code>C = sum(i * c_i) mod 251, L = n mod 16</code></p>
    </div>

    <div class="sidebar">
      <h3>CONTROLS QUICK CARD</h3>
      <p><strong>Arrows / WASD:</strong> Aim (Shift = fine 1)<br>
      <strong>0-9 + Tab + Bksp:</strong> Type exact ANG/PWR<br>
      <strong>Mouse Drag / Wheel:</strong> Direct aim &amp; power<br>
      <strong>Space / Enter:</strong> Throw floppy<br>
      <strong>Z / X / V / B:</strong> 360K / 1.44M / RAID / ZIP skip<br>
      <strong>P / C / G / M / H:</strong> Palette / CRT / Ghost / Mute / Help<br>
      <strong>F / E:</strong> Reduced motion / Type a seed (title)</p>
    </div>
  </div>

  <div class="sidebar">
    <h3>HOW TO TYPE AND PROOFREAD</h3>
    <p>Commands are typed in a terminal, in the folder with your files. To start a program you compiled there, put <code>.\\</code> (Windows PowerShell) or <code>./</code> (Linux, macOS) before its name: <code>./starter</code>. If a new program behaves like the one before it, delete <code>internal/temp/qbx.o</code> in the QB64-PE folder and compile again.</p>
    <ol>
      <li>Start with <strong>Listing 1 (STARTER.BAS)</strong>: two pages, a complete game for two. Compile with <code>qb64pe -x STARTER.BAS -o starter</code> and play. If it does not compile, compare the line the compiler names with the page.</li>
      <li>Make it yours: change a line, then type the <strong>add-ons</strong>. Each fits on a page and leaves you with a complete game.</li>
      <li>Before the long listing, type <strong>Listing 2 (PROOF.BAS)</strong>, the proofreader, and compile with <code>qb64pe -x PROOF.BAS -o proof</code>.</li>
      <li>Run <code>proof --selftest</code>. It checks <code>10 PRINT "SYSOP READY"</code> and must print <code>SELFTEST PASS (sample=F45)</code>.</li>
      <li>Type <strong>Listing 3 (QBARRAGE.BAS)</strong>, then run <code>proof QBARRAGE.BAS</code> and compare every 3-hex code plus the final <code>S1</code> and <code>S2</code> program card.</li>
      <li>If the third hex digit disagrees, line length changed (dropped or extra character). If only the first two digits disagree, look for a wrong character or adjacent swap. If a line fails twice, retype the whole line cleanly.</li>
    </ol>
    <h3>WHEN THE CODES STOP MATCHING</h3>
    <p>One dropped line moves every line after it, so hundreds of codes can disagree over a single mistake. Look for the first bad page, not for the longest list.</p>
    <ol>
      <li>Run <code>proof --pages QBARRAGE.BAS</code>. It prints one checkpoint per page. Compare them with the checkpoint printed at the foot of each page here and stop at the first one that differs.</li>
      <li>Run <code>proof --page 15 QBARRAGE.BAS</code> with that page number. It shows your rows with their codes. Read down the page to the first code that differs.</li>
      <li>If your next few codes match the page one line further down, you dropped a line: type it in. If they match one line further up, you have an extra line. If only that one code differs, retype that line.</li>
      <li>Save and go back to step 1. Your row numbers match the printed line numbers again up to the next mistake.</li>
    </ol>
    <p>Prefer to catch mistakes as you type? Instead of using the editor and page checks, run <code>proof --enter MYGAME.BAS STARTER.chk</code> beside the matching sheet. Type each source line without its number or code, including blank lines. Press Return. A different code means try that line again. A suggested skip is only a guess. Enter <code>*Q</code> alone to pause. Repeat the command to verify the saved lines and resume. If you edited a line, fix it in the editor first. Codes can coincide, so still compare the text when something looks wrong.</p>
    <p>If you also have the checksum sheet <code>QBARRAGE.chk</code>, <code>proof --check QBARRAGE.BAS QBARRAGE.chk</code> does the search for you and names the page and row. Its guide is advice: only matching codes, S1 and S2 make a PASS.</p>
  </div>

  <div class="sidebar proof-box">
    <h3>OFFLINE LINE &amp; FULL-FILE PROOFREADER (100% LOCAL)</h3>
    <input id="proofInput" type="text" value='10 PRINT "SYSOP READY"' oninput="updateProof()" placeholder="Paste or type any BASIC line to check its 3-hex proof code...">
    <div class="proof-out" id="proofOut"></div>
    <hr style="border-color:var(--dim);margin:12px 0;">
    <p style="margin:0 0 6px 0;">Check a whole typed file against the magazine checksum card:
      <select id="progSel" onchange="checkWholeFile()" style="background:var(--codebg);color:var(--hi);border:1px solid var(--fg);font-family:inherit;padding:2px 6px;">
        <option value="STARTER.BAS">STARTER.BAS</option>
        ${steps.map((p, i) => `<option value="${p.name}">MYGAME.BAS after add-on ${i + 1}</option>`).join("\n        ")}
        <option value="PROOF.BAS">PROOF.BAS</option>
        <option value="QBARRAGE.BAS" selected>QBARRAGE.BAS</option>
      </select>
    </p>
    <textarea id="fullInput" rows="4" oninput="checkWholeFile()" placeholder="Paste your typed BASIC listing here to pinpoint every mismatched line..." style="width:100%;box-sizing:border-box;background:var(--codebg);color:var(--hi);border:1px solid var(--mid);font-family:inherit;font-size:12px;padding:6px;"></textarea>
    <div class="proof-out" id="fullOut"></div>
  </div>
${sections}
<script>
const SHEETS = ${JSON.stringify(
  Object.fromEntries(
    [...progs, ...steps].map((p) => [
      p.name,
      { s1: p.s1, s2: p.s2, codes: p.rows.map((r) => r.code) },
    ])
  )
)};
function isWord(a){return(a>=65&&a<=90)||(a>=48&&a<=57)||a===36||a===37||a===38||a===33||a===35||a===95||a===46;}
function normLine(raw){let o="",inQ=false,pend=false,lastA=0;for(let i=0;i<raw.length;i++){const ch=raw[i];let a=ch.charCodeAt(0);if(a===34){inQ=!inQ;pend=false;o+=ch;lastA=a;}else if(inQ){o+=ch;lastA=a;}else if(a===32||a===9){pend=true;}else{if(a>=97&&a<=122)a-=32;if(pend&&o.length>0&&isWord(lastA)&&isWord(a))o+=" ";pend=false;o+=String.fromCharCode(a);lastA=a;}}return o;}
function lineProof(raw){const n=normLine(raw);let c=0;for(let i=0;i<n.length;i++)c=(c+(i+1)*n.charCodeAt(i))%251;return{n,c,code:c.toString(16).toUpperCase().padStart(2,"0")+(n.length%16).toString(16).toUpperCase()};}
${recoveryGuide.toString()}
function updateProof(){const raw=document.getElementById("proofInput").value;const p=lineProof(raw);document.getElementById("proofOut").innerHTML="Proof code: <strong>"+p.code+"</strong> | Length: "+raw.length+"/72 | Normalized: <code>"+p.n.replace(/&/g,"&amp;").replace(/</g,"&lt;")+"</code>";}
function checkWholeFile(){const txt=document.getElementById("fullInput").value;const out=document.getElementById("fullOut");if(!txt.trim()){out.textContent="";return;}const key=document.getElementById("progSel").value;const sheet=SHEETS[key];const lines=txt.replace(/\\r\\n/g,"\\n").replace(/\\r/g,"\\n").split("\\n");if(lines.length&&lines[lines.length-1]==="")lines.pop();let s1=0,s2=0,bad=[],typed=[];for(let i=0;i<lines.length;i++){const p=lineProof(lines[i]);typed.push(p.code);s1=(s1+p.c)%251;s2=(s2+s1)%251;if(i>=sheet.codes.length||p.code!==sheet.codes[i])bad.push("Line "+(i+1)+": got "+p.code+" want "+(sheet.codes[i]||"EOF"));}const h1=s1.toString(16).toUpperCase().padStart(2,"0"),h2=s2.toString(16).toUpperCase().padStart(2,"0");if(bad.length===0&&lines.length===sheet.codes.length&&h1===sheet.s1&&h2===sheet.s2){out.textContent="PASS: "+lines.length+" lines verified (S1="+h1+", S2="+h2+").";}else{out.textContent="MISMATCH: "+lines.length+"/"+sheet.codes.length+" lines, S1="+h1+" (want "+sheet.s1+"), S2="+h2+" (want "+sheet.s2+").\\nGUIDE (rows are yours, lines are printed)\\n"+recoveryGuide(typed,sheet.codes,${PAGE_LEN}).join("\\n")+"\\nFirst issues: "+bad.slice(0,5).join("; ");}}
updateProof();
</script>
</body>
</html>
`;
}

function main() {
  const args = process.argv.slice(2);
  let verifyBin = null;
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--verify" && i + 1 < args.length) {
      verifyBin = path.resolve(args[i + 1]);
      i++;
    }
  }

  fs.mkdirSync(LISTING_DIR, { recursive: true });
  const progs = [];
  const steps = [];

  for (const fname of [...TARGETS, ...STEPS.map((s) => `steps/${s.file}`)]) {
    const srcPath = path.join(ROOT, fname);
    const prog = analyzeProgram(srcPath);
    (TARGETS.includes(fname) ? progs : steps).push(prog);
    const stem = path.basename(fname, ".BAS");
    const txtPath = path.join(LISTING_DIR, `${stem}.listing.txt`);
    const chkPath = path.join(LISTING_DIR, `${stem}.chk`);
    fs.writeFileSync(txtPath, formatTextListing(prog), "utf8");
    fs.writeFileSync(chkPath, formatChkSheet(prog), "utf8");
    console.log(`[typeset] ${fname}: ${prog.lineCount} lines, S1=${prog.s1}, S2=${prog.s2}`);

    if (verifyBin) {
      const checkOut = execFileSync(verifyBin, ["--check", srcPath, chkPath], {
        cwd: ROOT,
        encoding: "utf8",
      }).trim();
      console.log(`[verify] ${checkOut}`);
      const codesOut = execFileSync(verifyBin, ["--codes", srcPath], {
        cwd: ROOT,
        encoding: "utf8",
      }).replace(/\r\n/g, "\n");
      const expectedCodes = formatChkSheet(prog);
      if (codesOut !== expectedCodes) {
        throw new Error(`PROOF.BAS --codes diverged from typesetter on ${fname}`);
      }
      console.log(`[ok] PROOF.BAS and typesetter agree bit-for-bit on ${fname}`);
    }
  }

  const htmlPath = path.join(LISTING_DIR, "qbarrage-magazine.html");
  fs.writeFileSync(htmlPath, buildHtmlMagazine(progs, steps), "utf8");
  console.log(`[typeset] magazine HTML written to listing/qbarrage-magazine.html`);
}

main();
