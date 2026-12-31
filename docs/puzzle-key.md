# One throw answer key

Each answer is the win nearest a common starting guess of 45 degrees and power 90. The neighboring miss changes one number by one. D hits the rival directly. S wins on splash. A # hits a building without scoring. A dot leaves the field.

| Card | Seed | Wins | Regions by size | Square side | Answer | Hit | Miss | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1023 | 39 | 30+5+4 | 1 | 64 77 | D | 63 77 | # |
| 2 | 1003 | 165 | 165 | 4 | 44 90 | D | 45 90 | . |
| 3 | 1018 | 1 | 1 | 1 | 83 100 | D | 84 100 | # |
| 4 | 1024 | 156 | 156 | 4 | 46 88 | D | 45 88 | # |
| 5 | 1005 | 3 | 1+1+1 | 1 | 56 97 | S | 57 97 | # |
| 6 | 1017 | 55 | 40+9+6 | 1 | 45 76 | D | 45 75 | # |
| 7 | 1001 | 309 | 309 | 4 | 39 72 | D | 40 72 | # |
| 8 | 1031 | 1 | 1 | 1 | 54 100 | D | 55 100 | # |
| 9 | 1032 | 8 | 2+1+1+1+1+1+1 | 1 | 56 93 | D | 57 93 | # |
| 10 | 1022 | 227 | 227 | 4 | 39 84 | D | 40 84 | . |

- **Wide** cards 2, 4, 7 and 10 have a four-by-four winning square. The answer nearest 45 90 can be right on the edge. Try 12 98 on card 7 instead. Changing either number or both by one still wins.
- **Narrow** cards 3 and 8 each have exactly one win. Both need full power. Aiming higher does not always help.
- **Split** cards 1, 5, 6 and 9 have more than one region. Two wins belong together if there is a path of winning cells between them moving one unit at a time along a single axis. Diagonal contact alone does not count.
- **Splash** on card 5 lands at 537,84 on the roof. The rival's center is 526,93. The squared distance is 202, inside the radius of 16. Compare 57 97. Try 90 1 for a self-hit on the same seed. On card 7, 13 92 splashes at 532,144, exactly 15 pixels from the rival's center.

## How the set was picked

The first 32 seeds, 1001 through 1032, were fixed before measuring. Each run starts the server generator from that seed, then calls the same SimThrow for every angle and power without carving. The scan covered 291,200 throws. Twenty-five skylines had at least one win and seven had none. No square reached side five, so none guarantees two units of movement on both controls. Scanning the batch with the Windows QB64-PE build, including process startup and measuring the grids locally, took 7.37 seconds on one machine.

For comparison the ten consecutive seeds 1006 through 1015 yielded 38, 0, 20, 0, 0, 7, 184, 3, 0, 155 winning cells respectively. Four had none. These are descriptions of the grids. Try mixing the cards and recording first guesses and retries before calling any group easier.

The [test](https://github.com/pueo-labs/qbarrage/blob/main/test/test_netplay.mjs) compares the printed answers and misses to independent fresh server starts. [Grid measurements](https://github.com/pueo-labs/qbarrage/blob/main/test/puzzle.mjs) count regions by flood fill. At each winning cell the largest square ending there is one plus the smallest side immediately above, left and diagonally above-left. A miss resets the side to zero.
