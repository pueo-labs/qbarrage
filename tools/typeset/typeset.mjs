#!/usr/bin/env node
// Tooling: Magazine listing typesetter for qbarrage.
// Computes docs/math.md Part 2 proof codes, emits plain-text magazine
// listings, .chk sheets, and a printable HTML issue, and cross-verifies
// every line against the compiled BASIC PROOF.BAS binary.

import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1")), "..", "..");
const LISTING_DIR = path.join(ROOT, "listing");
const TARGETS = ["PROOF.BAS", "QBARRAGE.BAS"];

function isWordChar(code) {
  return (
    (code >= 65 && code <= 90) ||
    (code >= 48 && code <= 57) ||
    code === 36 || code === 37 || code === 38 || code === 33 || code === 35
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
  const pageLen = 55;
  out.push(rule);
  out.push(`QBARRAGE MAGAZINE TYPE-IN LISTING :: ${prog.name}`);
  out.push(`LINES: ${prog.lineCount}   PROGRAM CODE: S1=${prog.s1}  S2=${prog.s2}`);
  out.push(rule);
  for (let i = 0; i < prog.rows.length; i++) {
    const r = prog.rows[i];
    if (i > 0 && i % pageLen === 0) {
      const prev = prog.rows[i - 1];
      out.push("-".repeat(86));
      out.push(`  PAGE CHECKPOINT @ LINE ${prev.lineNo}: S1=${hex2(prev.s1)}  S2=${hex2(prev.s2)}`);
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

function buildHtmlMagazine(progs) {
  const sections = progs
    .map((p, idx) => {
      const linesHtml = p.rows
        .map(
          (r) =>
            `<span class="ln">${String(r.lineNo).padStart(4, " ")}</span> ` +
            `<span class="src">${escHtml(r.raw.padEnd(72, " "))}</span> ` +
            `<span class="chk">${r.code}</span>`
        )
        .join("\n");
      return `
  <section class="listing-section">
    <h2>Listing ${idx + 1}: ${escHtml(p.name)}</h2>
    <p class="meta">Lines: <strong>${p.lineCount}</strong> | Program Checksum: <strong>S1=${p.s1} S2=${p.s2}</strong> | Max width: 72 columns</p>
    <pre class="listing">${linesHtml}</pre>
    <div class="card">
      <strong>PROGRAM CHECKSUM CARD (${escHtml(p.name)}):</strong>
      S1 = <code>${p.s1}</code> | S2 = <code>${p.s2}</code> | LINES = <code>${p.lineCount}</code>
    </div>
  </section>`;
    })
    .join("\n");

  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>QBARRAGE Issue #01 - Type-In Listing Edition</title>
<style>
  :root { --bg: #030a05; --fg: #36f56c; --mid: #1a8f40; --dim: #0d3d1c; --hi: #b5ffc8; }
  body { background: var(--bg); color: var(--fg); font-family: "Courier New", Consolas, monospace; margin: 24px auto; max-width: 960px; line-height: 1.35; }
  header { border: 2px solid var(--fg); padding: 18px 22px; margin-bottom: 24px; }
  h1 { margin: 0 0 6px 0; letter-spacing: 4px; color: var(--hi); }
  h2 { border-bottom: 1px solid var(--mid); padding-bottom: 4px; color: var(--hi); }
  .lead { color: var(--hi); margin: 4px 0 0 0; }
  .sidebar { border: 1px solid var(--mid); padding: 14px 18px; margin: 16px 0 24px 0; background: #051309; }
  pre.listing { font-size: 12px; overflow-x: auto; border: 1px solid var(--dim); padding: 12px; background: #020804; }
  .ln { color: var(--mid); user-select: none; }
  .chk { color: var(--hi); font-weight: bold; }
  .card { border: 1px dashed var(--fg); padding: 10px 14px; margin: 12px 0 28px 0; }
  .listing-section { page-break-before: always; }
  @media print {
    body { background: #fff; color: #000; max-width: none; margin: 10mm; }
    header, .sidebar, pre.listing, .card { background: #fff; color: #000; border-color: #000; }
    h1, h2, .lead, .chk { color: #000; }
    .ln { color: #555; }
    pre.listing { font-size: 8.5pt; line-height: 1.2; }
  }
</style>
</head>
<body>
  <header>
    <h1>Q B A R R A G E</h1>
    <p class="lead">ISSUE #01 :: TYPE-IN MAGAZINE EDITION FOR QB64 PHOENIX EDITION (v4.7.0)</p>
    <p>Two rival sysops. Two rooftops. One night skyline, and a crate of dead floppies.</p>
  </header>
  <div class="sidebar">
    <h3>HOW TO TYPE AND PROOFREAD</h3>
    <ol>
      <li>Type <strong>Listing 1 (PROOF.BAS)</strong> first and compile with <code>qb64pe -x PROOF.BAS -o proof</code>.</li>
      <li>Run <code>proof --selftest</code>. It computes the code of <code>10 PRINT "SYSOP READY"</code> and must print <code>SELFTEST PASS (sample=F45)</code>.</li>
      <li>Type <strong>Listing 2 (QBARRAGE.BAS)</strong>, then run <code>proof QBARRAGE.BAS</code> and compare every 3-hex code on the right margin plus the final <code>S1</code> and <code>S2</code> program card.</li>
      <li>If the third hex digit disagrees, the normalized line length changed (dropped or extra character). If only the first two digits disagree, look for a wrong character or adjacent swap. If a line fails twice, retype the whole line cleanly.</li>
    </ol>
  </div>
${sections}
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

  for (const fname of TARGETS) {
    const srcPath = path.join(ROOT, fname);
    const prog = analyzeProgram(srcPath);
    progs.push(prog);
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
  fs.writeFileSync(htmlPath, buildHtmlMagazine(progs), "utf8");
  console.log(`[typeset] magazine HTML written to listing/qbarrage-magazine.html`);
}

main();
