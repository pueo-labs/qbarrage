// Tooling: recovery guide shared by the magazine page and the tests.
// PROOF.BAS prints the same lines; test/test_proof.mjs compares the two.
// buildHtmlMagazine embeds this function's source, so keep it self-contained.

// typed and printed are arrays of 3-hex proof codes. Returns guidance lines.
// It never decides PASS or FAIL: the codes and S1/S2 do that.
export function recoveryGuide(typed, printed, pageLen = 55) {
  const REACH = 60, SYNC = 4, MAXHINTS = 8;
  const n = typed.length, m = printed.length;
  const T = (i) => typed[i - 1], E = (j) => printed[j - 1];
  const at = (j) =>
    `(page ${Math.floor((j - 1) / pageLen) + 1} row ${((j - 1) % pageLen) + 1})`;
  const span = (word, a, b) => (a === b ? `${word} ${a}` : `${word}s ${a}-${b}`);
  const syncs = (i, j) => {
    for (let k = 0; k < SYNC; k++) {
      if (i + k > n && j + k > m) return true;
      if (i + k > n || j + k > m || T(i + k) !== E(j + k)) return false;
    }
    return true;
  };
  const out = [];
  let i = 1, j = 1, run = 0;
  while (i <= n || j <= m) {
    if (i <= n && j <= m && T(i) === E(j)) {
      i++; j++; run++;
      continue;
    }
    if (out.length === MAXHINTS) {
      out.push("MORE: fix these first, then check again.");
      break;
    }
    let a = -1, b = -1, maxA = 0, maxB = 0, found = 0;
    if (i > n) {
      a = 0; b = m - j + 1; found = 1;
    } else if (j > m) {
      a = n - i + 1; b = 0; found = 1;
    } else {
      for (let w = 1; w <= REACH && found === 0; w++) {
        for (let c = -w; c <= w; c++) {
          const ta = c < 0 ? w + c : w, tb = c > 0 ? w - c : w;
          if (i + ta > n + 1 || j + tb > m + 1 || !syncs(i + ta, j + tb)) continue;
          found++;
          if (found === 1) { a = ta; b = tb; }
          maxA = Math.max(maxA, ta); maxB = Math.max(maxB, tb);
        }
      }
    }
    if (found === 0) {
      out.push(`LOST: nothing lines up from printed line ${j} ${at(j)}.`);
      break;
    }
    if (found > 1) {
      out.push(`UNCLEAR: repeated codes allow ${found} readings near row ${i}.`);
      out.push(`  Compare ${span("printed line", j, j + Math.max(maxB, 1) - 1)} ${at(j)} by eye.`);
    } else if (a === 0) {
      let lo = j;
      while (j - lo < run && E(lo - 1) === E(lo - 1 + b)) lo--;
      if (lo === j) {
        out.push(`MISSING: ${span("printed line", j, j + b - 1)} ${at(j)}.`);
      } else {
        out.push(`MISSING: ${b} of ${span("printed line", lo, j + b - 1)} ${at(lo)}.`);
        out.push("  Their codes repeat, so compare them all by eye.");
      }
    } else if (b === 0) {
      let lo = i;
      while (i - lo < run && T(lo - 1) === T(lo - 1 + a)) lo--;
      const where = j > m ? "after the last printed line" : `before printed line ${j} ${at(j)}`;
      if (lo === i) {
        out.push(`EXTRA: your ${span("row", i, i + a - 1)}, ${where}.`);
      } else {
        out.push(`EXTRA: ${a} of your ${span("row", lo, i + a - 1)}, ${where}.`);
        out.push("  Their codes repeat, so compare them all by eye.");
      }
    } else if (a === b) {
      out.push(`RETYPE: your ${span("row", i, i + a - 1)}, ${span("printed line", j, j + b - 1)} ${at(j)}.`);
    } else {
      out.push(`COMPARE: your ${span("row", i, i + a - 1)} with ${span("printed line", j, j + b - 1)} ${at(j)}.`);
    }
    i += a; j += b; run = 0;
  }
  return out;
}
