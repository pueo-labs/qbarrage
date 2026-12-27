#!/usr/bin/env node
// Test tooling only. Run from the repository root after build.sh.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { pathToFileURL } from "node:url";

const chrome = process.env.CHROME || "google-chrome";
const revision = "89302297f98e492c32c35c1b9a970790483fb274";
const files = {
  "vfs.js": "c573aeb305d393cde609123aaafb681f4a14c47b2d4061c6f2fb1d14aa99f4c6",
  "gx/gx.js": "407dde1dd99fe149fb15e3fe3ec2d4237cc48f74e267c9a9d60db7dc29bfe028",
  "qb.js": "f9653a4bbaae5603fcab83d62b8a792f4fa151f08e56933e3ba55f3c0d1c3682",
  "qb2js.js": "950da830291028798292d1a347a8bfff287c6e8a32ca6ac7026a59aa9c7124ea",
};

function fetchEngine(dir) {
  for (const [name, digest] of Object.entries(files)) {
    const url = `https://raw.githubusercontent.com/boxgaming/qbjs/${revision}/${name}`;
    const data = execFileSync("curl", ["-fsS", "--retry", "3", "--max-time", "30", url],
      { maxBuffer: 4 * 1024 * 1024 });
    assert.equal(createHash("sha256").update(data).digest("hex"), digest, name);
    fs.writeFileSync(path.join(dir, path.basename(name)), data);
  }
}

// Keep the listing routines intact. Adapt only the shared BASIC test driver.
function browserDriver(source, bad) {
  let driver = source;
  function change(pattern, replacement) {
    const parts = driver.split(pattern);
    assert.equal(parts.length, 2, `starter driver changed near ${pattern}`);
    driver = parts.join(replacement);
  }
  change("$CONSOLE:ONLY\n", "");
  change(/IF _COMMANDCOUNT > 0 THEN[^]*?END IF\n/, "");
  change("d = _DEST: _DEST _CONSOLE: PRINT msg: _DEST d", "PRINT msg");
  change("IF fails > 0 THEN SYSTEM 1", "IF fails = 0 THEN");
  change("SYSTEM 0", "END IF");
  // QBJS returns null for unassigned numeric functions. A miss is zero.
  change("loser <> 0", "loser + 0 <> 0");
  // Canvas antialiasing can shift the crater's RGB by one shade.
  change("POINT(x, 300) = night", "ABS(_RED32(POINT(x, 300)) - _RED32(night)) <= 1");
  // No need to search thousands of unwinnable throws after check 1.
  if (bad) change(/' 2\. In every city[^]*?' @more tests/, "");
  return driver;
}

function runBrowser(dir, source) {
  const page = path.join(dir, "driver.html");
  fs.writeFileSync(page, `<!doctype html>
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src file: 'unsafe-inline' 'unsafe-eval'">
<div id="gx-container"></div><div id="gx-footer"></div>
${Object.keys(files).map(name => `<script src="${path.basename(name)}"></script>`).join("\n")}
<pre id="result"></pre>
<script>
(async () => {
  const out = document.getElementById("result");
  try {
    const compiler = await _QBCompiler();
    const js = await compiler.compile(${JSON.stringify(source).replaceAll("<", "\\u003c")});
    const warnings = compiler.getWarnings();
    if (warnings.length) throw Error(JSON.stringify(warnings));
    const lines = [];
    QB.sub_Print = async args => lines.push(args[0]);
    const AsyncFunction = (async () => {}).constructor;
    await new AsyncFunction(js)();
    out.textContent = JSON.stringify(lines);
  } catch (error) {
    out.textContent = String(error.stack || error);
  }
})();
</script>`);
  const dom = execFileSync(chrome, ["--headless", "--disable-gpu", "--disable-background-networking",
    "--user-data-dir=" + path.join(dir, "profile"), "--virtual-time-budget=120000",
    "--dump-dom", pathToFileURL(page).href],
    { encoding: "utf8", timeout: 90000, stdio: ["ignore", "pipe", "ignore"] });
  const result = dom.match(/<pre id="result">([^]*?)<\/pre>/)?.[1];
  assert.ok(result?.startsWith("["), result || "No QBJS result from Chrome");
  return JSON.parse(result);
}

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage-qbjs-"));
try {
  console.log("QBJS", revision);
  fetchEngine(dir);
  for (const test of ["starter", "fractional", "step1", "step2", "step3", "step4"]) {
    const bad = test === "fractional";
    const base = "build/test_" + test;
    const native = execFileSync(path.resolve(base), { encoding: "utf8", timeout: 30000 }).trim();
    console.log(base, "QB64-PE", native);
    const name = bad ? "STARTER" : test.toUpperCase();
    const extra = test.startsWith("step") ? ", lit wall" : "";
    assert.equal(native, `${name} TESTS PASS (real ${name}.BAS: 5 landings, 24 rounds won, own goal${extra})`);
    const source = fs.readFileSync(base + ".bas", "utf8").replaceAll("\r\n", "\n");
    const lines = runBrowser(dir, browserDriver(source, bad));
    console.log(base, "QBJS", lines);
    if (bad) {
      // A crash, timeout or unrelated failure is not a successful control.
      assert.equal(lines.length, 5);
      for (const [i, line] of lines.entries()) {
        assert.ok(line.startsWith(`FAIL: angle ${30 + 10 * i} lands at 13, formula `), line);
      }
    } else {
      assert.deepEqual(lines, [native]);
    }
  }
} finally {
  fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 });
}
