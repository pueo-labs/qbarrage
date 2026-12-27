import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";

// The BASIC program owns every trajectory. Measure the resulting binary grid.
export function opening(binary, seed, angle = 45, power = 90) {
  const output = execFileSync(binary, ["--seed", String(seed), "--puzzle", String(angle), String(power)], {
    encoding: "utf8", timeout: 10000
  }).trim().split(/\r?\n/);
  const snapshot = output.filter(s => /^(SEED|SKY|POS|WIND) /.test(s));
  const rows = output.filter(s => s.startsWith("ARC ")).map((s, a) => {
    const [, number, cells] = s.match(/^ARC (\d+) ([DSX#.]{100})$/);
    assert.equal(Number(number), a);
    return " " + cells; // power is one-based
  });
  assert.equal(rows.length, 91);
  const wins = [];
  const side = Array.from({ length: 92 }, () => Array(101).fill(0));
  let largest = 0;
  for (let a = 0; a <= 90; a++) {
    for (let p = 1; p <= 100; p++) {
      if (!"DS".includes(rows[a][p])) continue;
      wins.push([a, p]);
      side[a + 1][p] = 1 + Math.min(side[a][p], side[a][p - 1], side[a + 1][p - 1]);
      largest = Math.max(largest, side[a + 1][p]);
    }
  }
  assert(output.includes("WINS " + wins.length));
  const guess = output.find(s => s.startsWith("GUESS ")).split(" ");
  assert.equal(guess.slice(1, 4).join(" "), [angle, power, rows[angle][power]].join(" "));
  const distance = ([a, p]) => (a - angle) ** 2 + (p - power) ** 2;
  const nearest = wins.slice().sort((u, v) => distance(u) - distance(v))[0];
  assert.equal(output.find(s => s.startsWith("NEAREST ")), nearest && "NEAREST " + nearest.join(" "));

  const remaining = new Set(wins.map(([a, p]) => a * 102 + p));
  const sizes = [];
  while (remaining.size) {
    const todo = [remaining.values().next().value];
    let count = 0;
    while (todo.length) {
      const cell = todo.pop();
      if (!remaining.delete(cell)) continue;
      count++;
      todo.push(cell - 1, cell + 1, cell - 102, cell + 102);
    }
    sizes.push(count);
  }
  sizes.sort((a, b) => b - a);
  return { seed, rows, snapshot, wins, sizes, largest, nearest, guess };
}
