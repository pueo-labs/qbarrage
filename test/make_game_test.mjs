#!/usr/bin/env node
// Builds build/test_game.bas and build/test_starter.bas: every declaration and
// routine of the real listing, with its main loop replaced by a test driver.
// The tests therefore run the listing itself, not a copy, and need no window.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const read = (p) => fs.readFileSync(path.join(root, p), "utf8").replace(/\r\n/g, "\n");
const cut = (text, mark) => {
  const parts = text.split(mark);
  if (parts.length !== 2) throw new Error(`expected exactly one ${JSON.stringify(mark)} (found ${parts.length - 1})`);
  return parts;
};

const join = (listing, from, to, driver, out, tweak = (t) => t) => {
  const [declarations, rest] = cut(tweak(read(listing)), from);
  const [, routines] = cut(rest, to);
  const [main, helpers] = cut(read(driver), "\n' === DRIVER ROUTINES ===\n");
  fs.mkdirSync(path.join(root, "build"), { recursive: true });
  fs.writeFileSync(path.join(root, "build", out), `$CONSOLE:ONLY\n${declarations}\n${main}\n${to.trimStart()}${routines}\n${helpers}`);
};

join("QBARRAGE.BAS", "\nInitDefaults\nLoadSettings\n", "\n' === PART 1:", "test/game_driver.bas", "test_game.bas", (t) =>
  t.replace("$RESIZE:SMOOTH\n", "")
);
// The starter paces itself by waiting; the test does not need to
join("STARTER.BAS", "\nSCREEN _NEWIMAGE", "\nSUB SetColors\n", "test/starter_driver.bas", "test_starter.bas", (t) =>
  // cut() stops the build if the wait is no longer where we expect it
  cut(cut(t, "        IF n MOD 4 = 0 THEN _LIMIT 60\n").join(""), "    _DELAY .15\n").join("")
);
