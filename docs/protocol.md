# Line protocol, version 1

Plain ASCII text over one TCP connection. One message per line, lines end with LF (CR before LF is accepted and ignored), at most 120 bytes per line. Words are separated by single spaces. Anyone with telnet or netcat can play; an agent needs nothing more than a socket.

TCP is a byte stream: QB64-PE's own documentation warns that "parts of messages can (and often do) arrive at different times" ([GET (TCP/IP)](https://qb64phoenix.com/qb64wiki/index.php/GET_(TCP/IP_statement))). Both sides buffer bytes until a full line arrives.

The server is authoritative: it alone simulates throws and reports results. Clients only send intent.

## Server to client

| line | meaning |
|---|---|
| `HELLO qbarrage 1` | Greeting with protocol version. An `INFO` line then says how to pick a role |
| `SEAT n` | You are player n (1 = left, 2 = right) |
| `SKY x w h` | One building: left edge x, width w, height h (pixels, ground at y = 0), one line per building |
| `SKYEND` | End of the skyline. `CRATER` lines before it are damage already done this round |
| `POS n x y` | Player n stands at x, y |
| `WIND a` | Wind acceleration for this round, integer px/s^2, positive pushes right |
| `TURN n` | Player n to throw |
| `SHOT n angle power` | Player n threw |
| `IMPACT x y what` | Where it landed; `what` is `SKY`, `PLAYER n` or `OFF` |
| `CRATER x y r` | Remove the skyline disc of radius r at x, y |
| `SCORE a b` | Round scores |
| `SEED n` | Match PRNG seed. Starts a state snapshot: forget the old terrain |
| `ROUND n` | Round number of this snapshot |
| `SPEC` | Sent instead of `SEAT n` when connected as a read-only spectator |
| `SAY n text` | Chat from player n |
| `INFO text` | Informational human-readable line (e.g. `HELP`, `MAP`); agents may ignore |
| `RULE key ...` | One throw-rule or match-setting line sent only in reply to `RULES`, ending with `RULE end` |
| `RESULT ...` | Paired TCP arena (`--arena K`) per-round outcome and end-of-arena verdict records |
| `PONG` | Reply to `PING` |
| `ERR text` | Your last line was rejected, with a reason |
| `BYE text` | Connection closing |

A client that tracks `SKY` and `CRATER` lines has the exact terrain the server uses. Agents should ignore record names they do not know, so the server can add records without a new protocol version.

## Joining: player or spectator

A new connection holds no seat. It becomes a player or a spectator once:

- `PLAY`, `NAME`, `FIRE` or `SAY` takes the next free seat at once and gets `SEAT n`.
- `WATCH` becomes a spectator at once and gets `SPEC`.
- `HELP`, `PING`, `STATUS`, `MAP` and `RULES` do not decide anything.
- With no decision after 3 seconds the server treats the connection as a player, so plain telnet works without typing anything first. `--seat-wait` sets the time (0.25 to 60 seconds; the minimum leaves a `WATCH` time to arrive).
- If both seats are taken, a would-be player becomes a spectator.

Only seated players start a round, and only a seated player leaving ends the match. The server has 8 connection slots and keeps one for each seat, so at most 6 spectators fit (7 with `--vs-ai`); the next one gets `BYE spectator seats are full`. A connection beyond the 8 slots gets `HELLO` and `BYE server is full`. After a `BYE` the server ignores input for up to a quarter second before it closes, so the line arrives even if the client was still sending.

With `--keep-alive` the server starts over after each match. Players and spectators are closed with `BYE`; a connection that has not picked a role yet stays, and its next command counts for the new match. A name belongs to the player who set it, not to the seat.

## State snapshot

At the start of a round, and when a spectator joins during one, the server sends one snapshot in this order, with no other records in between:

    SEED, ROUND, SKY (one or more), CRATER (zero or more), SKYEND, POS 1, POS 2, WIND, SCORE, TURN

Everything after `TURN` is live. A throw is reported as `SHOT`, `IMPACT`, then `CRATER` with the same x and y unless the impact was `OFF`. The server collects each connection's outgoing records during a tick (flushing early only if a single tick's burst would exceed the 64 KiB per-slot cap, well above the maximum 1,300-crater snapshot) and writes them in one `PUT` at the end of the tick and before closing a connection, so a tick's records leave together instead of splitting across separate writes; clients still buffer until LF because TCP is a byte stream.

**The snapshot is bounded [derived].** Every crater center is a pixel that was still solid, so it lies more than r = 12 px from every earlier center. Discs of radius 6 around the centers therefore do not overlap. They fit in a (640 + 12) by (225 + 12) box, and equal discs inside a convex region cover at most pi / sqrt(12) of it, which allows at most 1,239 craters. The server reserves 1,300.

A receiver that stops reading is dropped, not waited for: when a socket's send buffer is full the QB64-PE runtime marks the connection closed, so a stalled spectator cannot hold up the match.

## Throw rules

Use `POS n pX pY` as the player's feet. In [NETPLAY.BAS](../NETPLAY.BAS), `SimThrow` uses a 640 by 400 grid with y increasing upward. A building `SKY x w h` fills columns x through x + w - 1 and rows 0 through h - 1.

1. Launch at `(pX + 8s, pY + 14)`, with `s = +1` for seat 1 and `s = -1` for seat 2. Use the [flight equations and pixel walk](math.md#part-1-ballistics) at 60 ticks per second. Round each coordinate with `floor(value + 0.5)`. When step times tie, step in y first.
2. After each pixel step, leaving either side or falling below y = 0 gives `OFF`. A throw can fly above y = 399 and return. On the grid, test both players before terrain, including the thrower. A direct hit requires `abs(x - pX) <= 6` and `pY <= y <= pY + 16`.
3. On solid terrain, check splash damage. A hit within 16 pixels of a player's center, `(x - pX)^2 + (y - (pY + 8))^2 <= 256`, gives `PLAYER n`. Otherwise the impact is `SKY`. The crater radius is 12 pixels.
4. The other player scores when a player is hit, even on a self-hit. The first player to reach `--win-score` (default 3) wins. Read the final `SCORE a b` in seat order. Both players receive `BYE match complete`.

Send `RULES` at any time (before taking a seat, as a player, or as a spectator) to receive the exact constants `SimThrow` uses and the active match settings in one burst ending with `RULE end`. The server never sends `RULE` lines unasked, so older clients that reject unknown records stay unaffected.

    RULE grid 640 400
    RULE launch 8 14
    RULE box 6 0 16
    RULE splash 16 0 8
    RULE physics 200 357.7708763999664 60
    RULE flight 15
    RULE crater 12
    RULE wind 60
    RULE winscore 3
    RULE turntimeout 60
    RULE end

| key | fields | meaning |
|---|---|---|
| `grid` | `w h` | Playable field width and height in pixels (`0 <= x < w`, `0 <= y < h`) |
| `launch` | `dx dy` | Release point `(pX + s * dx, pY + dy)` with `s = +1` for seat 1, `-1` for seat 2 |
| `box` | `halfW yMin yMax` | Direct hit when `abs(x - pX) <= halfW` and `pY + yMin <= y <= pY + yMax` |
| `splash` | `r dx dy` | Splash disc of radius `r` around `(pX + dx, pY + dy)` on solid terrain |
| `physics` | `grav vmax ticks` | Gravity (`px/s^2`), top speed at power 100 (`px/s`), and ticks per second (`dt = 1 / ticks`) |
| `flight` | `maxSec` | Maximum simulated flight time in seconds (`t < maxSec`) |
| `crater` | `r` | Crater radius in pixels |
| `wind` | `maxWind` | Maximum wind magnitude (`-maxWind` to `+maxWind` px/s^2) |
| `winscore` | `n` | Active `--win-score` points required to win the match |
| `turntimeout` | `sec` | Active `--turn-timeout` in seconds |
| `end` | (none) | End of the `RULES` burst |

## Paired TCP arena (`--arena K`)

Start the server with `--serve PORT --arena K --vs-ai N` (`K >= 1`, `--vs-ai` required) to evaluate any TCP agent against built-in AI tier `N` over `K` paired skylines (`2K` rounds). For each skyline `pair = 1..K`:

1. Leg 1 places the agent on Seat 1 (left) and the built-in AI on Seat 2 (right).
2. Leg 2 restores the exact untouched skyline and wind and swaps rooftops: the server sends `SEAT 2` before the round snapshot so the agent throws from Seat 2 (right) while the AI throws from Seat 1 (left). Before the next pair's Leg 1, the server sends `SEAT 1` again.
3. The same rooftop throws first on both legs (`2 - (pair mod 2)`), matching `--bench` in [docs/math.md](math.md#19-arena-benchmark-paired-rounds-and-the-interval).

Each round ends on a hit (`reason hit`), a turn timeout (`reason forfeit`, loss for the timed-out side), or 30 throws without a hit (`reason unfinished`, excluded from decisive `wins + losses`). Every `RESULT` record stays within the 120-byte plain-ASCII line limit and is only emitted when `--arena` is active:

```
RESULT round <n> pair <p> leg <1|2> agent_seat <1|2> winner <A|B|DRAW> reason <hit|forfeit|unfinished>
RESULT arena wins <w> losses <l> unfinished <u> total <2P> rate <pct> ci <lo> <hi>
RESULT verdict <A_stronger|B_stronger|inconclusive> ci_method <wilson95|clopper_pearson_upper95>
```

Optional arena flags emit additional `RESULT` lines after `RESULT verdict` and before `BYE match complete`:

```
RESULT stop pairs <P> max <K> evalue <val>
RESULT ref floor wins <w> losses <l> unfinished <u> total <2P> rate <pct> ci <lo> <hi>
RESULT ref ceiling wins <w> losses <l> unfinished <u> total <2P> rate <pct> ci <lo> <hi>
```

- `--arena-stop` enables anytime-valid paired sequential stopping (`docs/math.md` Section 1.9). Checks run only after completed skyline pairs (`leg 2`) so seat symmetry and first-thrower parity stay intact. When the paired betting e-process crosses 40.0 and agrees with the 95% interval verdict, the server stops early and emits `RESULT stop`.
- `--ref-rows` evaluates two in-process scale baselines over the exact same `P` paired skylines against `--vs-ai N`: `floor` (the always-55-degrees fallback thrower) and `ceiling` (exact integer `(angle, power)` search using the server's `SimThrow`, hitting first try whenever a legal hit exists; benchmark row only, not an AI tier).
- Premature client disconnect or `QUIT` ends the match with `BYE` and emits no partial `RESULT arena` or `RESULT verdict`.

The end-of-arena `RESULT arena` and `RESULT verdict` lines are sent right before `BYE match complete`, and the server also prints a `--bench`-style summary to stdout. With `n = (wins + losses) / 2` skyline units, `ci_method` is `wilson95` (Wilson 95% interval from [docs/math.md](math.md#19-arena-benchmark-paired-rounds-and-the-interval)) when `0 < wins < wins + losses`, and `clopper_pearson_upper95` (exact one-sided 95% Clopper-Pearson bound `1 - 0.05^(1/n)` at 0% and its complement `0.05^(1/n)` at 100%) at boundary counts. `verdict` is `A_stronger` when `lo > 50%`, `B_stronger` when `hi < 50%`, and `inconclusive` otherwise.

## Client to server

| line | meaning |
|---|---|
| `PLAY` | Take a seat now |
| `NAME text` | Display name, up to 16 printable characters |
| `FIRE angle power` | Integers: angle 0 to 90 degrees toward the opponent, power 1 to 100 |
| `SAY text` | Chat, up to 80 printable characters |
| `HELP` | Request concise command summary (replied via `INFO` lines) |
| `MAP` | Request a live ASCII skyline view (replied via `INFO` lines) |
| `STATUS` | Request round, active turn, wind, score, and remaining turn clock (`INFO`) |
| `RULES` | Request the server's throw constants and active match settings (replied via `RULE` lines ending with `RULE end`) |
| `PING` | Keepalive check (server replies `PONG`) |
| `WATCH` | Become a read-only spectator, at any time before taking a seat or before the round starts |
| `QUIT` | Leave; the server replies `BYE` and closes |

## Rules

- Unknown commands, out-of-range numbers, lines over 120 bytes and non-printable bytes get `ERR` and are otherwise ignored. Telnet negotiation bytes (IAC sequences, `0xFF`) are discarded before line framing.
- Each connection may send 30 lines per clock second. Further lines in that second get `ERR rate limit exceeded` and are ignored. A legal `FIRE` on the player's own turn is never limited. After any `ERR` to a `FIRE`, it is still that player's turn unless a `TURN` line says otherwise, so an agent should wait a second and send again. A connection that sends more than 300 lines in one second is closed with `BYE`.
- A player who does not fire within 60 seconds of `TURN` forfeits the turn. Three forfeits in a row by the same player end the match. The count starts again with every throw.
- A player who waits 15 minutes for an opponent without sending a line gets `BYE` and frees the seat. `--lobby-wait` sets the time in seconds, and any line, such as `PING`, starts it again.
- A connection that sends an HTTP request line or a line over 120 bytes before it has a seat or watches is closed. Otherwise a web page could use the browser on the host's own machine, whose address is trusted, to take a seat.
- Default host policy is loopback-only (see the README): peers whose address is not `127.0.0.1` or `::1` are closed before `HELLO`. `--lan` allows RFC1918 private addresses plus loopback; `--internet` accepts any peer and prints an explicit cleartext warning. For remote play use the tunnel in [remote-play.md](remote-play.md) instead; it carries this protocol unchanged.
- Spectators receive all game-state broadcasts (`SKY`, `POS`, `WIND`, `TURN`, `SHOT`, `IMPACT`, `CRATER`, `SCORE`, `SAY`, `BYE`) and may send `MAP`, `HELP`, `STATUS`, `RULES`, `PING`, or `QUIT`, but `FIRE` and `SAY` return `ERR`.

## The terminal client

`netplay --join` and `--watch` keep reading the network while the player types. The unsent line is redrawn under whatever arrives.

| client state | leaves on |
|---|---|
| waiting for a match | snapshot ends with `TURN` |
| their throw | `TURN` with our seat number |
| your throw | a complete, legal throw is sent |
| sent, waiting | `SHOT` (accepted) or `ERR` (back to your throw) |

`MAP`, `STATUS`, `RULES`, `SAY` and rejected input never use up the turn. An illegal or early throw is not sent; an early one stays in the edit line.

Every record is checked for its fields, ranges and place in the sequence before it changes the terrain, the turn or the screen. A throw is drawn only once its `SHOT`, `IMPACT` and `CRATER` all agree. Anything malformed, unknown or longer than 120 bytes ends the session with `PROTOCOL ERROR` and exit code 3. Remote text is shown with every non-printable byte replaced by `?`, so a server cannot send terminal control codes to the screen.

Input options: `--input file` reads commands appended to a file (for scripts), and `--line-input` waits for a full line only on your throw. On Linux and macOS the client switches the terminal to unbuffered input with `stty` and restores it on exit. On Windows it reads key positions as a US keyboard; with another layout use `--line-input`. Digits come from the top row there: the number pad shares its key codes with the arrow keys, so both are ignored.

The skyline shows `.` along the last throw and `*` where the server says it landed, also on top of a player.

## Timing a throw from a spectator

For [issue 34](https://github.com/pueo-labs/qbarrage/issues/34), use the optional Node test probe with an explicitly chosen match. It sends only `WATCH` and `PING`, waits for complete lines and writes one JSON report to standard output. It records no names, chat, addresses or terrain. A one-minute deadline and 1 MiB input limit bound the run.

Run these commands in three terminals from the checkout. Start the player after the probe prints its ready message.

    build/netplay --serve 4000 --seed 4242 --vs-ai 2 --seat-wait 2
    node test/turn_gap.mjs 127.0.0.1 4000
    node tools/example-agent/agent.mjs 127.0.0.1 4000

For an authorized two-machine comparison on a trusted LAN, add `--lan` to the server and run only the probe on the second machine with the server's LAN address. The protocol is cleartext. Keep the seed, player, hardware and receiver fixed. Repeat each configuration and compare medians and individual samples within each category.

- `pingMs` includes server scheduling and command processing. It is an application round trip.
- `shotMs` measures arrival of the complete SHOT line since connect. `gapMs` measures the interval from that line to the complete next TURN or final BYE. Separate ordinary turns, next-round snapshots and match endings using `end`.
- `shotEvent` and `endEvent` count receiver data callbacks from one. Equal event numbers mean both line endings arrived in the same callback. TCP may split or combine writes arbitrarily. This observation cannot establish packet counts, server send time or the cause of delay.

The automated loopback test checks parsing, completion, and per-tick write coalescing (`shotEvent === endEvent` on every throw and at most one data event per server tick without a wall-clock timing threshold). A real link comparison is still useful to measure off-loopback latency reduction.
