# Agent and Telnet Play Guide

qbarrage puts humans and agents on one plain-text TCP line protocol ([docs/protocol.md](protocol.md)). No REST API, no SDK lock-in, and no extra dependencies are required.

## Quick start: play from telnet or netcat

Terminal 1 (authoritative server, loopback-only by default):

```sh
./build/netplay --serve 4000 --seed 42424 --vs-ai 2
```

Terminal 2 (human player over raw TCP):

```sh
telnet 127.0.0.1 4000
```

Useful interactive commands once connected:

- `PLAY` takes a seat at once, `WATCH` only looks. Typing nothing for 3 seconds also takes a seat.
- `NAME MyHandle` sets your rooftop callsign.
- `MAP` renders a live 64x16 ASCII skyline with player markers (`1`, `2`) and craters.
- `STATUS` prints round number, active turn, wind, score, and remaining turn clock.
- `RULES` prints the server's throw constants (grid, launch offset, hit box, splash, physics) and active match settings.
- `FIRE 52 68` throws at 52 degrees toward your opponent with power 68.
- `SAY nice shot` broadcasts a chat line.
- `QUIT` leaves cleanly.

For colorized phosphor terminal play with live parabolic trajectory arcs (`.` and `*`), use the built-in client:

```sh
./build/netplay --join 127.0.0.1:4000 --ansi    # P1 Phosphor Green
./build/netplay --join 127.0.0.1:4000 --amber   # P3 Phosphor Amber
```

## Quick start: run an automated agent or benchmark

1. **Reference Node agent** ([tools/example-agent/agent.mjs](../tools/example-agent/agent.mjs)):
   ```sh
   ./build/netplay --serve 4000 --vs-ai 2 --log match.log
   node tools/example-agent/agent.mjs 127.0.0.1 4000 SOLVER-JS
   ```
2. **Built-in BASIC bot client:**
   ```sh
   ./build/netplay --bot 127.0.0.1:4000 --tier 3
   ```
3. **Spectator terminal (`--watch`):**
   ```sh
   ./build/netplay --watch 127.0.0.1:4000 --ansi
   ```
4. **AI benchmark (`--bench`, no sockets):**
   ```sh
   ./build/netplay --bench 300 --t1 2 --t2 3 --seed 7
   ```
   Side A uses tier `--t1` and side B tier `--t2`. Every skyline is played twice with the rooftops swapped, and the score comes with a 95% interval ([math.md](math.md) 1.9). Twenty rounds are rarely enough to tell two tiers apart; 300 take a few seconds.
5. **Paired TCP agent arena (`--arena K`):**
   ```sh
   ./build/netplay --serve 4000 --arena 20 --vs-ai 2 --seed 7 --ref-rows --arena-stop
   node tools/example-agent/agent.mjs 127.0.0.1 4000 SOLVER-JS
   ```
   Plays up to `K` skylines twice each (`2K` rounds) with rooftops swapped on the identical untouched skyline and wind (matching `--bench` on the same `--seed`). The server sends `SEAT 1` / `SEAT 2` before each leg's snapshot, emits structured `RESULT round`, `RESULT arena`, and `RESULT verdict` lines before `BYE match complete`, and prints the `--bench`-style summary with its `ci_method` (`wilson95` inside `(0, 1)`, exact one-sided `clopper_pearson_upper95` at 0% or 100%). Add `--ref-rows` (also supported on `--bench`) to include floor (always-55-degrees fallback) and ceiling (exact `SimThrow` solver) benchmark rows on the exact same skylines. Add `--arena-stop` to stop lopsided runs early on a completed pair boundary once the anytime-valid paired e-process crosses 40.0 and matches the interval verdict. For slower agents (such as LLM-backed players), raise `--turn-timeout` (default 60 seconds); a timeout in arena mode ends that round as `reason forfeit`.

## How the reference agent handles a blocked skyline

The agent searches whole angles from 10 through 86 degrees, starting near the wind optimum. It rounds the solved power to a legal integer before walking each arc against the current skyline and both players. The first predicted hit wins the search. If every route is blocked, it prefers a path that could reach the target once the obstruction clears. Among those paths it picks the crater nearest the target outside its own splash radius. If no such crater is available, it cycles through full-power angles from 30 through 82.

The agent skips its last accepted angle until it tries another or gets a fresh round. A refused command never became a shot, so the agent can retry that command unchanged. To replay the regression case, add `--seed 2001 --vs-ai 3 --log match.log` to a fresh server. Compare consecutive `SHOT 1` records within each round. The TCP suite checks seeds 2001 through 2060.

## Writing your own agent

Any language that can open a TCP socket and read newline-delimited ASCII lines can play qbarrage:

1. Connect to `127.0.0.1:4000` and read until `\n`.
2. Send `RULES` to read the server's throw constants (`RULE grid`, `launch`, `box`, `splash`, `physics`, `flight`, `crater`, `wind`, `winscore`, `turntimeout` through `RULE end`), then send `PLAY` or `NAME <name>` to take a seat without waiting and record your `SEAT n` (`1` = left, `s = +1`; `2` = right, `s = -1`). Update your seat whenever a new `SEAT n` arrives between rounds (used by `--arena K` to swap rooftops).
3. Populate a `w x h` boolean grid (from `RULE grid`, `640 x 400`) from `SKY x w h` lines (ground is `y = 0`, sky is `y = h - 1`) and update it on every `CRATER x y r` by clearing `(ix - x)^2 + (iy - y)^2 <= r^2`. Clear the whole grid on `SEED`.
4. Read `POS 1 x y`, `POS 2 x y`, and `WIND a`.
5. When `TURN <your_seat>` arrives, feed the values from `RULES` (see [throw rules](protocol.md#throw-rules)) into the [power solver](math.md#17-exact-power-solver-for-target-dx-dy-and-ai-learning) and send `FIRE <angle> <power>\n`.
6. Treat `ERR` after a `FIRE` as "not thrown": it is still your turn, so wait a second and send a legal throw again. Otherwise the turn is lost when its 60 seconds run out.
7. Ignore `INFO` lines (reserved for human-readable `HELP`, `MAP`, and `STATUS` output).
