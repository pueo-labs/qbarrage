#!/usr/bin/env node
// Tooling: packs the built programs into one ready-to-play archive, then
// unpacks it in a fresh folder and runs what is inside.
// Usage, after build.sh or build.ps1: node tools/package.mjs QB64PE_FOLDER
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync, spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const compiler = process.argv[2] && path.resolve(process.argv[2]);
if (!compiler || !fs.existsSync(path.join(compiler, "licenses", "license_qb64.txt"))) {
  console.error("Usage: node tools/package.mjs QB64PE_FOLDER (the one with licenses/ in it)");
  process.exit(2);
}
const win = process.platform === "win32";
const osName = { win32: "windows", darwin: "macos", linux: "linux" }[process.platform];
const name = `qbarrage-${osName}-${process.arch}`;
const exe = win ? ".exe" : "";
const dot = win ? ".\\" : "./";
const programs = ["qbarrage", "nocarrier", "starter", "proof", "netplay"];
const check = (cond, what) => {
  if (!cond) throw new Error(what);
};
// Windows ships a tar that also writes zip files; a Unix tar may shadow it
const tar = win ? path.join(process.env.SystemRoot, "System32", "tar.exe") : "tar";

const trouble = {
  windows: `Windows may say it protected your PC, because the programs are not signed.
Choose "More info", then "Run anyway".`,
  macos: `These programs are for Macs with Apple silicon and are not notarized, so
macOS blocks them at first. Remove the download mark in this folder:
    xattr -dr com.apple.quarantine .
Or try to open one, then allow it under System Settings, Privacy & Security.
Nobody has checked the picture and the sound on a Mac yet. Reports help.`,
  linux: `You need Ubuntu 24.04, Debian 13, Fedora 39 or newer (glibc 2.38), and a
desktop with X11 or XWayland and OpenGL. If a library is missing, install
these (Debian and Ubuntu names; the last one is only for netplay):
    libgl1 libglu1-mesa libx11-6 libxcursor1 libxi6 libxinerama1 libxrandr2
    libasound2t64 libcurl4t64`,
}[osName];

const start = win
  ? `Extract the whole zip file first. Then double-click nocarrier.exe for the
story game, or qbarrage.exe for the classic duel.`
  : `Open a terminal in this folder and type one of these:
    ./nocarrier      the story game
    ./qbarrage       the classic duel`;

const guide = `QBARRAGE
Two rival sysops, two rooftops, and a crate of dead floppies.

PLAY
${start}

NO CARRIER, the story game: point with the mouse and click to throw, or use
the arrow keys and Enter. 1 to 6 pick a disk, A and D walk, R repeats your
last aim, F fast-forwards, Esc pauses. Options has calm motion and sound.

QBARRAGE, the duel: press Enter to start against the computer. Type an angle,
Tab, a power, and Space to throw. Or drag with the mouse. H shows all the
keys. On the title screen: 1 to 4 pick the opponent, P the color, F less
motion, E types a seed, so you and a friend get the same city.

THE OTHER PROGRAMS
    ${dot}starter${exe}      the two-page game for two, small enough to type in
    ${dot}proof${exe}        checks a listing you typed; run it from a terminal
    ${dot}netplay${exe}      play over a network; run it from a terminal

ONE THROW
Pick a card from puzzles.md. The roof strips and answer key are separate.
After guessing, try ${dot}netplay${exe} --seed 1023 --puzzle 45 90 in a terminal.

READ IT, CHANGE IT, TYPE IT
Try ${dot}proof${exe} --enter MYGAME.BAS STARTER.chk to check each line.
The source of every program is in this folder, and qbarrage-magazine.html is
the printable listing with a proofreader in it; open it in a browser. The
steps folder has the four add-ons for the starter. The compiler is QB64 Phoenix
Edition: https://qb64phoenix.com

IF IT DOES NOT START
${trouble}

The game sends nothing over the network. Only netplay does, and only when you
host or join. Settings are kept in qbarrage.cfg and nocarrier.sav next to
the games.

Home: https://github.com/pueo-labs/qbarrage
License: Apache 2.0 (LICENSE). The licenses folder covers the QB64-PE runtime
that is built into the programs.
`;

const dist = path.join(root, "dist");
const stage = path.join(dist, name);
fs.rmSync(dist, { recursive: true, force: true });
fs.mkdirSync(stage, { recursive: true });
for (const p of programs) {
  fs.copyFileSync(path.join(root, "build", p + exe), path.join(stage, p + exe));
  fs.chmodSync(path.join(stage, p + exe), 0o755);
  fs.copyFileSync(path.join(root, `${p.toUpperCase()}.BAS`), path.join(stage, `${p.toUpperCase()}.BAS`));
}
fs.cpSync(path.join(root, "steps"), path.join(stage, "steps"), { recursive: true });
for (const f of ["qbarrage-magazine.html", "STARTER.chk", "PROOF.chk", "QBARRAGE.chk"]) fs.copyFileSync(path.join(root, "listing", f), path.join(stage, f));
const pages = ["puzzles.md", "puzzle-key.md", "puzzle-roofs.txt"];
for (const f of pages) fs.copyFileSync(path.join(root, "docs", f), path.join(stage, f));
fs.copyFileSync(path.join(root, "LICENSE"), path.join(stage, "LICENSE"));
fs.cpSync(path.join(compiler, "licenses"), path.join(stage, "licenses"), { recursive: true });
check(!/[^\x00-\x7f]/.test(guide) && guide.split("\n").every((l) => l.length <= 80), "PLAY.txt must be plain text, 80 columns");
fs.writeFileSync(path.join(stage, "PLAY.txt"), win ? guide.replace(/\n/g, "\r\n") : guide);

const archive = path.join(dist, name + (win ? ".zip" : ".tar.gz"));
execFileSync(tar, [win ? "-acf" : "-czf", archive, "-C", dist, name], { env: { ...process.env, COPYFILE_DISABLE: "1" } });
fs.rmSync(stage, { recursive: true });

// Now be the person who downloads it: a new folder with a space in its name
const home = fs.mkdtempSync(path.join(os.tmpdir(), "qbarrage pack "));
try {
  execFileSync(tar, ["-xf", archive, "-C", home]);
  const at = path.join(home, name);
  const run = (p, args, want) => {
    const r = spawnSync(path.join(at, p + exe), args, { cwd: at, encoding: "utf8", timeout: 30000 });
    check(r.status === 0 && r.stdout.includes(want), `${p} ${args.join(" ")}: exit ${r.status} ${r.error ?? ""}\n${r.stdout}${r.stderr}`);
  };
  run("proof", ["--selftest"], "PASS");
  for (const p of ["STARTER", "PROOF", "QBARRAGE"]) run("proof", ["--check", `${p}.BAS`, `${p}.chk`], "PASS");
  run("netplay", ["--test-policy"], "PASS");
  run("netplay", ["--seed", "1023", "--puzzle", "45", "90"], "NEAREST 64 77");
  for (const f of pages) check(fs.readFileSync(path.join(at, f)).equals(fs.readFileSync(path.join(root, "docs", f))), f + " changed in transit");
  check(fs.readdirSync(path.join(at, "licenses")).length > 25, "license texts are missing");
  // Nothing outside the archive but parts of the operating system
  if (process.platform === "darwin") {
    for (const p of programs) {
      const libs = execFileSync("otool", ["-L", path.join(at, p)], { encoding: "utf8" }).split("\n").slice(1).map((l) => l.trim()).filter(Boolean);
      const foreign = libs.filter((l) => !/^(\/usr\/lib\/|\/System\/Library\/)/.test(l));
      check(foreign.length === 0, `${p} needs libraries a Mac does not have: ${foreign}`);
    }
    execFileSync("codesign", ["--verify", path.join(at, "qbarrage")]);
  }
  if (process.platform === "linux") {
    // PLAY.txt names these packages and this glibc; keep the two in step
    const known = /^(libGLU?|libX11|libXrandr|libcurl|libstdc\+\+|libm|libgcc_s|libc)\.so\.\d+$/;
    for (const p of programs) {
      const dump = (flag) => execFileSync("objdump", [flag, path.join(at, p)], { encoding: "utf8", maxBuffer: 1 << 26 });
      const unknown = [...dump("-p").matchAll(/NEEDED\s+(\S+)/g)].map((m) => m[1]).filter((l) => !known.test(l));
      check(unknown.length === 0, `${p} needs a library PLAY.txt does not mention: ${unknown}`);
      const minor = Math.max(...[...dump("-T").matchAll(/GLIBC_2\.(\d+)/g)].map((m) => Number(m[1])));
      check(minor <= 38, `${p} needs glibc 2.${minor}, PLAY.txt says 2.38`);
    }
  }
  if (process.platform === "linux" && spawnSync("sh", ["-c", "command -v Xvfb && command -v xdotool"]).status === 0) {
    execFileSync("bash", [path.join(root, "test", "test_window.sh"), path.join(at, "qbarrage"), path.join(at, "starter"), "", path.join(at, "nocarrier")], { stdio: "inherit" });
  }
} finally {
  fs.rmSync(home, { recursive: true, force: true });
}
console.log(`PACKAGE PASS: dist/${path.basename(archive)}, ${(fs.statSync(archive).size / 1048576).toFixed(1)} MB, unpacked and run`);
