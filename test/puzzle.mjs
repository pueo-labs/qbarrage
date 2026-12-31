import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";

// Independent grid analyzer (4-connected regions, largest all-winning square,
// and exact outcome counts) used to cross-check NETPLAY.BAS --puzzle output.
export function analyzeGrid(rawRows) {
  assert.equal(rawRows.length, 91);
  const rows = rawRows.map((r) => {
    if (r.length === 100) return " " + r;
    assert.equal(r.length, 101);
    return r;
  });
  const counts = { D: 0, S: 0, X: 0, "#": 0, ".": 0 };
  const wins = [];
  const side = Array.from({ length: 92 }, () => Array(101).fill(0));
  let largest = 0, sqA = 0, sqP = 0;
  for (let a = 0; a <= 90; a++) {
    for (let p = 1; p <= 100; p++) {
      const ch = rows[a][p];
      assert.ok(Object.hasOwn(counts, ch), `unexpected cell symbol: ${ch}`);
      counts[ch]++;
      if (ch !== "D" && ch !== "S") continue;
      wins.push([a, p]);
      side[a + 1][p] = 1 + Math.min(side[a][p], side[a][p - 1], side[a + 1][p - 1]);
      if (side[a + 1][p] > largest) {
        largest = side[a + 1][p];
        sqA = a;
        sqP = p;
      }
    }
  }
  assert.equal(counts.D + counts.S + counts.X + counts["#"] + counts["."], 9100);
  assert.equal(counts.D + counts.S, wins.length);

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
  const squareOrigin = largest > 0 ? [sqA - largest + 1, sqP - largest + 1] : null;
  return { rows, counts, wins, sizes, largest, squareOrigin };
}

// The BASIC program owns every trajectory. Measure and cross-check its grid.
export function opening(binary, seed, angle = 45, power = 90, seat = 1) {
  const args = ["--seed", String(seed), "--puzzle", String(angle), String(power)];
  if (seat !== 1) args.push("--seat", String(seat));
  const output = execFileSync(binary, args, {
    encoding: "utf8", timeout: 10000
  }).trim().split(/\r?\n/);
  const snapshot = output.filter(s => /^(SEED|SKY|POS|WIND) /.test(s));
  const rawRows = output.filter(s => s.startsWith("ARC ")).map((s, a) => {
    const [, number, cells] = s.match(/^ARC (\d+) ([DSX#.]{100})$/);
    assert.equal(Number(number), a);
    return cells;
  });
  const { rows, counts, wins, sizes, largest, squareOrigin } = analyzeGrid(rawRows);
  assert.ok(output.includes(`P${seat} | D direct  S splash  X self  # building  . off`));
  assert.ok(output.includes("WINS " + wins.length));
  const guess = output.find(s => s.startsWith("GUESS ")).split(" ");
  assert.equal(guess.slice(1, 4).join(" "), [angle, power, rows[angle][power]].join(" "));
  const distance = ([a, p]) => (a - angle) ** 2 + (p - power) ** 2;
  const nearest = wins.slice().sort((u, v) => distance(u) - distance(v))[0];
  assert.equal(output.find(s => s.startsWith("NEAREST ")), nearest && "NEAREST " + nearest.join(" "));

  const expectedCounts = `COUNTS D ${counts.D} S ${counts.S} X ${counts.X} # ${counts["#"]} . ${counts["."]}`;
  assert.equal(output.find(s => s.startsWith("COUNTS ")), expectedCounts);
  const expectedRegions = `REGIONS ${sizes.length} ${sizes.length ? sizes.join("+") : "0"}`;
  assert.equal(output.find(s => s.startsWith("REGIONS ")), expectedRegions);
  const expectedSquare = squareOrigin ? `SQUARE ${largest} ${squareOrigin[0]} ${squareOrigin[1]}` : "SQUARE 0";
  assert.equal(output.find(s => s.startsWith("SQUARE ")), expectedSquare);
  if (squareOrigin) {
    const [a0, p0] = squareOrigin;
    for (let da = 0; da < largest; da++) {
      for (let dp = 0; dp < largest; dp++) {
        assert.ok("DS".includes(rows[a0 + da][p0 + dp]), `non-winning cell inside SQUARE at ${a0 + da},${p0 + dp}`);
      }
    }
  }
  const explainLine = output.find(s => s.startsWith("EXPLAIN "));
  assert.ok(explainLine && !/[^\x20-\x7e]/.test(explainLine), `missing or non-ASCII EXPLAIN: ${explainLine}`);
  const explain = explainLine.slice("EXPLAIN ".length);
  const cell = rows[angle][power];
  if (cell === "D") assert.ok(explain.startsWith(`direct hit on P${3 - seat} `));
  else if (cell === "S") assert.ok(explain.startsWith(`splash hit on P${3 - seat} `));
  else if (cell === "X") assert.ok(explain.startsWith(`self-hit on P${seat} `));
  else if (cell === "#") assert.ok(explain.startsWith("hit building "));
  else assert.ok(explain.startsWith("flew "));
  if (!"DS".includes(cell)) {
    if (nearest) assert.ok(explain.includes(`nearest win ${nearest[0]} ${nearest[1]} (`));
    else assert.ok(explain.includes("no winning opening throw"));
  }
  return { seed, seat, rows, snapshot, counts, wins, sizes, largest, squareOrigin, nearest, guess, explain };
}
