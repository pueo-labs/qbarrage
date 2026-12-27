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

const join = (listing, from, to, driver, out, tweak = (t) => t, fill = (t) => t) => {
  const [declarations, rest] = cut(tweak(read(listing)), from);
  const [, routines] = cut(rest, to);
  const [main, helpers] = cut(fill(read(driver)), "\n' === DRIVER ROUTINES ===\n");
  fs.mkdirSync(path.join(root, "build"), { recursive: true });
  fs.writeFileSync(path.join(root, "build", out), `$CONSOLE:ONLY\n${declarations}\n${main}\n${to.trimStart()}${routines}\n${helpers}`);
};

join("QBARRAGE.BAS", "\nInitDefaults\nLoadSettings\n", "\n' === PART 1:", "test/game_driver.bas", "test_game.bas", (t) =>
  t.replace("$RESIZE:SMOOTH\n", "")
);
// The starter paces itself by waiting; the test does not need to.
// cut() stops the build if the wait is no longer where we expect it.
const hurry = (t) => cut(cut(t, "        IF n MOD 4 = 0 THEN _LIMIT 60\n").join(""), "    _DELAY .15\n").join("");
const starter = [`\nSCREEN _NEWIMAGE`, "\nSUB SetColors\n", "test/starter_driver.bas"];
join("STARTER.BAS", ...starter, "test_starter.bas", hurry);
// Browser regression control. The original fractional lookup passes QB64-PE.
join("STARTER.BAS", ...starter, "test_fractional.bas", (t) =>
  cut(hurry(t), "POINT(INT(x), INT(y))").join("POINT(x, y)")
);
// Each intermediate listing has to play on its own in both engines.
for (let i = 1; i <= 4; i++) {
  const next = i === 1 ? "" : "cityNo = cityNo + 1\n";
  join(`steps/STEP${i}.BAS`, ...starter, `test_step${i}.bas`, hurry, (t) =>
    cut(cut(t, "' @next city\n").join(next), "' @more tests\n").join(read("test/lamp_driver.bas"))
      .replace("STARTER TESTS PASS (real STARTER.BAS:", `STEP${i} TESTS PASS (real STEP${i}.BAS:`)
      .replace("own goal)", "own goal, lit wall)")
  );
}
// The final add-on also exercises seeded cities and the rival in QB64-PE.
join("steps/STEP4.BAS", ...starter, "test_steps.bas", hurry, (t) =>
  cut(cut(t, "' @next city\n").join("cityNo = cityNo + 1\n"), "' @more tests\n").join(read("test/steps_driver.bas"))
    .replace("STARTER TESTS PASS (real STARTER.BAS:", "STEPS TESTS PASS (real STEP4.BAS:")
);
// The cover-disk game: its rules, script and saving, with a bot in both chairs
join("NOCARRIER.BAS", "\n' === MAIN ===\n", "\n' === ROUTINES ===\n", "test/nocarrier_driver.bas", "test_nocarrier.bas", (t) =>
  cut(t, "$RESIZE:STRETCH\n").join("")
);
