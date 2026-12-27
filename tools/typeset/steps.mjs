// Tooling: turns two real source files into the few lines a reader has to type
// to get from one to the other, and the tour from the small game to the big one.

export const STEPS = [
  {
    file: "STEP1.BAS", title: "Lights on",
    intro: "Give every tower lit windows. A floppy knows what it hit only by the color under it, so the one line that asks about colors has to change too.",
    idea: "The picture is the map. Only walls, players and lit windows are solid. A faint edge left by drawing a crater in a browser cannot stop a throw.",
    tries: ["Put the old color check back and throw at a window. What happens, and why?", "Draw a moon with <code>Disc</code> at the end of <code>BuildCity</code>. Which colors make it solid?"],
  },
  {
    file: "STEP2.BAS", title: "City numbers",
    intro: "Type a number from 1 to 9999. City 42 has the same towers, the same lit windows and the same wind today, tomorrow and on a friend's machine.",
    idea: "A computer's dice are a long fixed list of numbers. A city number says where in the list to start.",
    tries: ["Swap city numbers with a friend and see who needs fewer throws.", "Take <code>+ roundNo</code> out of the <code>RANDOMIZE</code> line. What is different in round 2 now?"],
  },
  {
    file: "STEP3.BAS", title: "The computer throws back",
    intro: "Player 2 becomes the computer. It does not calculate the arc. It throws, looks where the floppy came down, and corrects the power, as you do.",
    idea: "Try, measure the miss, correct by a part of it. You steer a bicycle the same way.",
    tries: ["Change <code>/ 10</code> to <code>/ 3</code>, then to <code>/ 40</code>. One swings back and forth, one creeps. Then read line @stuck: why does the one that creeps so often try another arc?", "Behind a tall tower it can take many throws. Can you give it a better idea?"],
  },
  {
    file: "STEP4.BAS", title: "Aim with the arrow keys",
    intro: "No more typing numbers. Left and right turn a small pointer, up and down set the power, Enter throws, Esc quits. Your last aim is still there on your next turn.",
    idea: "A game waits for keys in a loop and redraws only what changed.",
    tries: ["Let Page Up (key number 18688) and Page Down (20736) change the power by 5 at once.", "Let two people play again, both with arrow keys. Which lines need to know whose turn it is?"],
  },
];

// Where each idea lives in the full game. Routines are looked up by name, so
// the build stops if one is renamed.
export const TOUR = [
  ["Throw", "WalkChord4", "visits every pixel between two frames, so nothing can be jumped over"],
  ["the color check (add-on 1)", "CheckHitPixel%", "looks in a table of solid pixels instead of asking the screen"],
  ["Disc", "CarveCrater", "clears the same round hole from that table, and puts out windows"],
  ["the city number (add-on 2)", "SeedPrng", "brings its own dice, so the city does not depend on QB64-PE's"],
  ["Rival (add-on 3)", "ComputeAiShot", "solves the throw exactly, then misses a little on purpose"],
  ["Aim (add-on 4)", "StepAim", "takes numbers, arrows and the mouse, and never stops the picture"],
];

export const PARTS = {
  1: "settings, colors, stars and the city",
  2: "rounds, throws, craters and hits",
  3: "the computer opponent",
  4: "sound made from numbers",
  5: "keys, mouse and what happens when",
  6: "everything you see",
};

// Longest common subsequence, then neighboring changes joined into edits.
// Line numbers are those of the new file: if a reader works from the top down,
// their editor shows the same numbers.
export function edits(oldLines, newLines) {
  const n = oldLines.length, m = newLines.length;
  const best = Array.from({ length: n + 1 }, () => new Int32Array(m + 1));
  for (let i = n - 1; i >= 0; i--) for (let j = m - 1; j >= 0; j--) best[i][j] = oldLines[i] === newLines[j] ? best[i + 1][j + 1] + 1 : Math.max(best[i + 1][j], best[i][j + 1]);
  const out = [];
  let i = 0, j = 0, cur = null;
  while (i < n || j < m) {
    if (i < n && j < m && oldLines[i] === newLines[j]) {
      cur = null; i++; j++;
      continue;
    }
    if (!cur) out.push((cur = { at: j, gone: [], add: [] }));
    if (j >= m || (i < n && best[i + 1][j] >= best[i][j + 1])) cur.gone.push(oldLines[i++]);
    else cur.add.push(newLines[j++]);
  }
  return out;
}

// "@stuck" in a question becomes the number of the line it asks about
export function question(text, lines) {
  return text.replace("@stuck", () => {
    const at = lines.findIndex((l) => l.includes("ABS(landX - wasX)"));
    if (at < 0) throw new Error("the line for a stuck computer is gone");
    return String(at + 1);
  });
}

export function applyEdits(oldLines, list) {
  const mine = [...oldLines];
  for (const e of list) {
    const found = mine.splice(e.at, e.gone.length, ...e.add);
    if (found.join("\n") !== e.gone.join("\n")) throw new Error(`edit at line ${e.at + 1} does not fit`);
  }
  return mine;
}

export function say(e) {
  const first = e.at + 1, last = e.at + e.add.length;
  const lines = (a, b) => (a === b ? `line ${a}` : `lines ${a}-${b}`);
  if (e.gone.length === 0) return `After line ${e.at}, add ${lines(first, last)}`;
  const old = lines(first, e.at + e.gone.length);
  if (e.add.length === 0) return `Delete ${old}`;
  if (e.gone.length === e.add.length) return `Retype ${old}`;
  return `Replace ${old} with ${lines(first, last)}`;
}
