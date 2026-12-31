# One floppy, one throw

Choose a row. You are seat 1 on the left. Can you knock the other sysop offline on your first throw? Write down your angle from 0 to 90 and power from 1 to 100. Positive wind pushes right. Each coordinate gives the player's feet, in pixels above the bottom on a 640 by 400 field. The server releases the disk eight pixels to the right of your feet and fourteen up. The offline type-in uses a different origin.

| Card | Seed | Wind | Left x,y | Right x,y |
| --- | --- | --- | --- | --- |
| 1 | 1023 | 25 | 85,162 | 509,94 |
| 2 | 1003 | 40 | 77,119 | 541,205 |
| 3 | 1018 | 37 | 76,215 | 520,97 |
| 4 | 1024 | -13 | 89,191 | 553,189 |
| 5 | 1005 | -32 | 71,177 | 526,85 |
| 6 | 1017 | 12 | 74,186 | 523,129 |
| 7 | 1001 | 50 | 68,202 | 544,145 |
| 8 | 1031 | -38 | 81,111 | 538,109 |
| 9 | 1032 | -15 | 85,140 | 566,101 |
| 10 | 1022 | 36 | 83,189 | 525,224 |

## Try a skyline

For card 1, open two terminals at the project root after building. In an unpacked archive, open both terminals in the archive folder and replace build/ with ./ in each command. On Windows add the .exe extension. Start a fresh local server in the first terminal.

    build/netplay --serve 4000 --seed 1023 --vs-ai 1 --win-score 1

Join in the second terminal. Read the skyline, wait for TURN 1, then type the two numbers with a space between them and press Return. The server has a 60 second turn clock. Only this first throw counts for the puzzle. Quit and restart with the same seed for a clean attempt. A second turn in the same game can have craters.

    build/netplay --join 127.0.0.1:4000

For a paper game use the [roof strips](puzzle-roofs.txt). Read the width/height pairs from left to right, starting at x = 0. Every strip ends at x = 640. Sketch on square paper at ten pixels per square. The other 22 seeds are there for comparison and can have no solution.

## Check a guess

After guessing, replace 45 and 90 below with your numbers. This local command opens no socket. It prints all 91 angles and then your outcome and the nearest winning angle and power, if any.

    build/netplay --seed 1023 --puzzle 45 90

Each ARC row starts with an angle. Its 100 symbols run from power 1 to 100. D means a direct hit, S a winning splash, X a self-hit, # a building and . a flight off the field. GUESS reports the impact coordinates. NEAREST minimizes the sum of squared angle and power differences. Ties go to the lower angle, then the lower power. COUNTS breaks down all 9,100 legal throws by outcome, REGIONS counts 4-connected winning islands by size, SQUARE gives the largest all-winning square side and its lower-left angle/power origin, and EXPLAIN says why your guess hit or missed and how far it was from the nearest win. Add `--seat 2` to inspect the right rooftop on the same untouched skyline. Keep the [answer key](puzzle-key.md) separate until everyone has tried.

The [server rules](https://github.com/pueo-labs/qbarrage/blob/main/docs/protocol.md#throw-rules) give the exact launch and collision math.
