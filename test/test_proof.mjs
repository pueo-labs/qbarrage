#!/usr/bin/env node
// Recovery-guide tests for PROOF.BAS: planted mistakes in the real listing and
// in small files with repeated codes. Every case must stay a FAIL, name the
// right place, and read the same in BASIC and in the magazine page.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import vm from "node:vm";
import { execFile, spawnSync } from "node:child_process";
import { recoveryGuide } from "../tools/typeset/guide.mjs";

const PROOF = process.argv[2];
if (!PROOF) {
  console.error("Usage: node test/test_proof.mjs <path-to-proof-binary>");
  process.exit(2);
}
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-proof-"));

function run(args) {
  return new Promise((resolve) => {
    execFile(path.resolve(PROOF), args, { encoding: "utf8", maxBuffer: 1 << 24 }, (err, stdout) =>
      resolve({ code: err ? err.code : 0, lines: stdout.replace(/\r/g, "").split("\n").filter(Boolean) })
    );
  });
}

function check(cond, label) {
  if (!cond) throw new Error(label);
}

// Every space whose loss joins two names must change the code of its line,
// above all before names that start with an underscore (IF _KEYDOWN).
async function droppedSpaces() {
  const joins = /[A-Za-z0-9_.$%&!#]/;
  let count = 0;
  for (const name of ["STARTER.BAS", "steps/STEP4.BAS", "PROOF.BAS", "QBARRAGE.BAS"]) {
    const printed = [], typed = [];
    for (const l of fs.readFileSync(name, "utf8").replace(/\r/g, "").split("\n")) {
      let quoted = false;
      for (let i = 1; i < l.length - 1; i++) {
        if (l[i] === '"') quoted = !quoted;
        if (quoted || l[i] !== " " || !joins.test(l[i - 1]) || !joins.test(l[i + 1])) continue;
        printed.push(l);
        typed.push(l.slice(0, i) + l.slice(i + 1));
      }
    }
    const [a, b] = await Promise.all([sheetFor(printed), sheetFor(typed)]);
    printed.forEach((l, i) => check(a[i] !== b[i], `${name}: a dropped space goes unnoticed: ${typed[i]}`));
    count += printed.length;
  }
  return count;
}

let fileNo = 0;
function write(text) {
  const p = path.join(dir, `t${++fileNo}.txt`);
  fs.writeFileSync(p, text);
  return p;
}

const listing = fs.readFileSync("QBARRAGE.BAS", "utf8").replace(/\r/g, "").replace(/\n$/, "").split("\n");
// PRINT three times shares a code; the rest are distinct.
const repeats = ["CLS", "X = 1", "PRINT", "PRINT", "PRINT", "Y = 2", "Z = 3", "W = 44", "BEEP", "END"];

const drop = (src, line, count = 1) => src.filter((_, i) => i < line - 1 || i >= line - 1 + count);
const insert = (src, line, text) => [...src.slice(0, line - 1), text, ...src.slice(line - 1)];
const change = (src, line, text) => src.map((l, i) => (i === line - 1 ? text : l));

// Seven typed mistakes, one of three equal lines dropped, then one more typo:
// the two-line hint jumps past the limit of eight.
function manyHints() {
  const printed = Array.from({ length: 80 }, (_, i) => `V${i} = ${i * 7}`);
  printed.splice(60, 0, "PRINT", "PRINT", "PRINT");
  let typed = [...printed];
  for (let i = 0; i < 7; i++) typed[i * 8 + 1] += "1";
  typed[75] += "1";
  typed = drop(typed, 61);
  return [printed, typed];
}

const cases = [
  ["single typo", listing, change(listing, 300, listing[299] + "9"), ["RETYPE: your row 300, printed line 300 (page 6 row 25)."]],
  ["dropped last line of a page", listing, drop(listing, 55), ["MISSING: printed line 55 (page 1 row 55)."]],
  ["dropped first line of a page", listing, drop(listing, 56), ["MISSING: printed line 56 (page 2 row 1)."]],
  ["extra line before a page break", listing, insert(listing, 55, "QQ = 7"), ["EXTRA: your row 55, before printed line 55 (page 1 row 55)."]],
  ["extra line after a page break", listing, insert(listing, 56, "QQ = 7"), ["EXTRA: your row 56, before printed line 56 (page 2 row 1)."]],
  ["missing last line", listing, drop(listing, listing.length), [`MISSING: printed line ${listing.length} `]],
  ["extra last line", listing, [...listing, "QQ = 7"], [`EXTRA: your row ${listing.length + 1}, after the last printed line.`]],
  ["whole page skipped", listing, drop(listing, 111, 55), ["MISSING: printed lines 111-165 (page 3 row 1)."]],
  ["typo, then a dropped line", listing, drop(change(listing, 300, listing[299] + "9"), 812),
    ["RETYPE: your row 300, printed line 300 (page 6 row 25).", "MISSING: printed line 812 (page 15 row 42)."]],
  ["two swapped lines", repeats, ["CLS", "X = 1", "PRINT", "PRINT", "PRINT", "Z = 3", "Y = 2", "W = 44", "BEEP", "END"],
    ["RETYPE: your rows 6-7, printed lines 6-7 (page 1 row 6)."]],
  ["one of three lines with the same code dropped", repeats, drop(repeats, 4),
    ["MISSING: 1 of printed lines 3-5 (page 1 row 3).", "  Their codes repeat, so compare them all by eye."]],
  ["one more line with a repeated code", repeats, insert(repeats, 4, "PRINT"),
    ["EXTRA: 1 of your rows 3-6, before printed line 6 (page 1 row 6).", "  Their codes repeat, so compare them all by eye."]],
  ["competing readings", ["A = 1", ...Array(6).fill("PRINT")], Array(6).fill("PRINT"),
    ["UNCLEAR: repeated codes allow 2 readings near row 1.", "  Compare printed line 1 (page 1 row 1) by eye."]],
  ["nothing in common", listing.slice(0, 200), listing.slice(400, 600).map((l) => l + "Q"), ["LOST: nothing lines up from printed line 1 (page 1 row 1)."]],
  ["seven typos, then a two-line hint", ...manyHints(), [
    ...Array.from({ length: 7 }, (_, i) => `RETYPE: your row ${i * 8 + 2}, printed line ${i * 8 + 2} (page 1 row ${i * 8 + 2}).`),
    "MISSING: 1 of printed lines 61-63 (page 2 row 6).", "  Their codes repeat, so compare them all by eye.", "MORE: fix these first, then check again.",
  ]],
];

async function sheetFor(src) {
  const out = await run(["--codes", write(src.join("\n") + "\n")]);
  check(out.code === 0, "--codes failed");
  return out.lines;
}

const codesOf = (sheet) => sheet.filter((l) => !l.startsWith("PROG ")).map((l) => l.split(" ")[1]);

async function runCase([label, printed, typed, want]) {
  const [sheet, typedSheet] = await Promise.all([sheetFor(printed), sheetFor(typed)]);
  const js = recoveryGuide(codesOf(typedSheet), codesOf(sheet));
  const chk = write(sheet.join("\n") + "\n");
  for (const eol of ["\n", "\r\n"]) {
    const res = await run(["--check", write(typed.join(eol) + eol), chk]);
    const text = res.lines.join("\n");
    check(res.code === 1 && text.includes("PROOF CHECK FAIL"), `${label}: must stay a FAIL`);
    check(res.lines[0].startsWith("GUIDE"), `${label}: guide comes first, got ${res.lines[0]}`);
    check(res.lines.length <= 32, `${label}: output runs to ${res.lines.length} lines`);
    const guide = res.lines.slice(1, 1 + js.length);
    check(JSON.stringify(guide) === JSON.stringify(js), `${label}: BASIC and page disagree\n${guide.join("\n")}\n--\n${js.join("\n")}`);
    check(!/^(MISSING|EXTRA|RETYPE|COMPARE|UNCLEAR|LOST|MORE):/.test(res.lines[1 + js.length]), `${label}: extra guidance`);
    want.forEach((w, i) => check(guide[i]?.startsWith(w), `${label}: want "${w}", got "${guide[i]}"`));
    check(guide.length === want.length, `${label}: got ${guide.length} guide lines, want ${want.length}`);
  }
}

async function cleanCase() {
  const chk = write((await sheetFor(listing)).join("\n") + "\n");
  for (const eol of ["\n", "\r\n"]) {
    const res = await run(["--check", write(listing.join(eol) + eol), chk]);
    check(res.code === 0 && res.lines.length === 1 && res.lines[0].startsWith("PROOF CHECK PASS"), "clean listing must pass with no guide");
  }
}

// The print-only route: checkpoints, then one page, with no checksum sheet.
async function printOnlyRoute() {
  const shown = fs.readFileSync("listing/QBARRAGE.listing.txt", "utf8").split("\n").map((l) => l.trim()).filter((l) => l.startsWith("PAGE "));
  const typed = write(drop(listing, 812).join("\n") + "\n");
  const pages = (await run(["--pages", typed])).lines.filter((l) => l.startsWith("PAGE "));
  const firstBad = shown.findIndex((l, i) => pages[i] !== l) + 1;
  check(firstBad === 15, `first bad checkpoint is page ${firstBad}, want 15`);
  const html = fs.readFileSync("listing/qbarrage-magazine.html", "utf8");
  check(shown.every((l) => html.includes(`<p class="page-foot">${l}</p>`)), "page feet in the magazine match the text listing");
  const page = (await run(["--page", "15", typed])).lines;
  check(page.length === 57 && page[0].startsWith(" 771: "), `--page 15 shows 55 rows, got ${page.length}`);
  const printedCodes = codesOf(await sheetFor(listing));
  const row = page.findIndex((l, i) => l.slice(6, 9) !== printedCodes[770 + i]);
  check(770 + row + 1 === 812, `first differing row is ${770 + row + 1}, want 812`);
}

// The proofreader inside the magazine page: run its script on a bare stand-in
// for the page, paste every program, then one with a mistake.
async function magazineScript() {
  const html = fs.readFileSync("listing/qbarrage-magazine.html", "utf8");
  const [, script] = html.match(/<script>([\s\S]*)<\/script>/);
  const parts = {};
  for (const id of ["proofInput", "proofOut", "progSel", "fullInput", "fullOut"]) {
    check(html.includes(`id="${id}"`), `the page has no ${id}`);
    parts[id] = { value: "", textContent: "", innerHTML: "" };
  }
  parts.proofInput.value = '10 PRINT "SYSOP READY"';
  const page = vm.createContext({ document: { getElementById: (id) => parts[id] } });
  vm.runInContext(script, page);
  check(parts.proofOut.innerHTML.includes("<strong>F45</strong>"), `sample line shows ${parts.proofOut.innerHTML}`);
  const names = [...html.matchAll(/<option value="([^"]+)"/g)].map((m) => m[1]);
  check(names.length === 7, `${names.length} programs to choose from`);
  const paste = (name, text) => {
    parts.progSel.value = name;
    parts.fullInput.value = text;
    vm.runInContext("checkWholeFile()", page);
    return parts.fullOut.textContent;
  };
  for (const name of names) {
    const lines = fs.readFileSync(name.startsWith("STEP") ? `steps/${name}` : name, "utf8").replace(/\r/g, "").split("\n");
    for (const eol of ["\n", "\r\n", "\r"]) check(paste(name, lines.join(eol)).startsWith("PASS"), `page rejects ${name}: ${parts.fullOut.textContent.slice(0, 200)}`);
    const said = paste(name, drop(lines, 60).join("\n"));
    check(said.startsWith("MISMATCH") && /\b60\b/.test(said), `page on ${name} without line 60: ${said.slice(0, 300)}`);
  }
}

function checkedEntry() {
  const sheet = "listing/STARTER.chk";
  const clean = fs.readFileSync("STARTER.BAS", "utf8").replace(/\r/g, "");
  const rows = clean.replace(/\n$/, "").split("\n");
  const dest = path.join(dir, "my copy.bas");
  const saved = () => fs.readFileSync(dest, "utf8").replace(/\r/g, "");
  function feed(lines, wanted = 0, chk = sheet) {
    // LINE INPUT waits for input at EOF. Always supply a terminator and a timeout.
    const r = spawnSync(path.resolve(PROOF), ["--enter", dest, chk], {
      input: [...lines, "*Q", ""].join("\n"), encoding: "utf8", timeout: 15000
    });
    check(!r.error && r.status === wanted, "entry " + (r.error || r.stdout.slice(-250)));
    return r.stdout;
  }

  const done = feed(rows);
  check(done.includes("PROOF CHECK PASS") && !done.includes("REFUSED") && saved() === clean, "clean entry");
  fs.unlinkSync(dest);
  const planted = rows.flatMap(line => [line + "X", line]);
  const retry = feed(planted);
  check(retry.match(/REFUSED line/g)?.length === rows.length && saved() === clean, "one refusal per row");
  fs.unlinkSync(dest);
  const first = feed([...rows.slice(0, 9), rows[10], ...rows.slice(9, 56)]);
  check(first.includes("Maybe line 11") && first.includes("REFUSED line 10"), "skipped line");
  check(saved() === rows.slice(0, 56).join("\n") + "\n", "pause on page two");
  const resume = feed(rows.slice(56));
  check(resume.includes("1-56 verified") && resume.includes("PROOF CHECK PASS") && saved() === clean, "resume");
  check(feed([]).includes("PROOF CHECK PASS") && saved() === clean, "already complete");

  for (const [text, warning] of [
    [rows.slice(0, 55).concat("BAD").join("\n") + "\n", "file line 56 (page 2 row 1)"],
    [rows[0], "add a newline"],
    [clean + "BAD\n", "extra file line"]
  ]) {
    fs.writeFileSync(dest, text);
    check(feed([], 1).includes(warning) && saved() === text, warning);
  }
  fs.unlinkSync(dest);
  const bad = path.join(dir, "bad.chk");
  for (const broken of ["", "2 D10\n", fs.readFileSync(sheet, "utf8").replace("PROG 24", "PROG 25")]) {
    fs.writeFileSync(bad, broken);
    check(feed([], 1, bad).includes("invalid checksum") && !fs.existsSync(dest), "invalid sheet");
  }
  console.log("PROOF ENTRY PASS (clean, refusals, hints, resume, damaged files and sheets)");
}

try {
  checkedEntry();
  const results = await Promise.allSettled([...cases.map(runCase), cleanCase(), printOnlyRoute(), magazineScript(), droppedSpaces()]);
  const failed = results.filter((r) => r.status === "rejected").map((r) => r.reason.message);
  if (failed.length > 0) {
    console.error("PROOF GUIDE TESTS FAIL:\n" + failed.join("\n"));
    process.exitCode = 1;
  } else {
    console.log(`PROOF GUIDE TESTS PASS (${cases.length} planted mistakes with LF and CRLF, clean listing, print-only route, the magazine's own proofreader, ${results.at(-1).value} dropped spaces)`);
  }
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
