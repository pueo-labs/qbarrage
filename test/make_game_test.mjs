#!/usr/bin/env node
// Builds build/test_game.bas: every declaration and routine of the real
// QBARRAGE.BAS, with its main loop replaced by test/game_driver.bas. The tests
// therefore run the listing itself, not a copy, and need no window.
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

const game = read("QBARRAGE.BAS");
const [declarations, rest] = cut(game, "\nInitDefaults\nLoadSettings\n");
const [, routines] = cut(rest, "\n' === PART 1:");
const [main, helpers] = cut(read("test/game_driver.bas"), "\n' === DRIVER ROUTINES ===\n");
fs.mkdirSync(path.join(root, "build"), { recursive: true });
fs.writeFileSync(
  path.join(root, "build", "test_game.bas"),
  `$CONSOLE:ONLY\n${declarations.replace("$RESIZE:SMOOTH\n", "")}\n${main}\n' === PART 1:${routines}\n${helpers}`
);
