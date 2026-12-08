# Line protocol, version 1

Plain ASCII text over one TCP connection. One message per line, lines end with LF (CR before LF is accepted and ignored), at most 120 bytes per line. Words are separated by single spaces. Anyone with telnet or netcat can play; an agent needs nothing more than a socket.

TCP is a byte stream: QB64-PE's own documentation warns that "parts of messages can (and often do) arrive at different times" ([GET (TCP/IP)](https://qb64phoenix.com/qb64wiki/index.php/GET_(TCP/IP_statement))). Both sides buffer bytes until a full line arrives.

The server is authoritative: it alone simulates throws and reports results. Clients only send intent.

## Server to client

| line | meaning |
|---|---|
| `HELLO qbarrage 1` | Greeting with protocol version |
| `SEAT n` | You are player n (1 = left, 2 = right) |
| `SKY x w h` | One building: left edge x, width w, height h (pixels, ground at y = 0), one line per building |
| `SKYEND` | End of the skyline |
| `POS n x y` | Player n stands at x, y |
| `WIND a` | Wind acceleration for this round, integer px/s^2, positive pushes right |
| `TURN n` | Player n to throw |
| `SHOT n angle power` | Player n threw |
| `IMPACT x y what` | Where it landed; `what` is `SKY`, `PLAYER n` or `OFF` |
| `CRATER x y r` | Remove the skyline disc of radius r at x, y |
| `SCORE a b` | Round scores |
| `SEED n` | Match PRNG seed (informational, sent before `SKY`) |
| `SPEC` | Sent instead of `SEAT n` when connected as a read-only spectator |
| `SAY n text` | Chat from player n |
| `INFO text` | Informational human-readable line (e.g. `HELP`, `MAP`); agents may ignore |
| `PONG` | Reply to `PING` |
| `ERR text` | Your last line was rejected, with a reason |
| `BYE text` | Connection closing |

A client that tracks `SKY` and `CRATER` lines has the exact terrain the server uses.

## Client to server

| line | meaning |
|---|---|
| `NAME text` | Display name, up to 16 printable characters |
| `FIRE angle power` | Integers: angle 0 to 90 degrees toward the opponent, power 1 to 100 |
| `SAY text` | Chat, up to 80 printable characters |
| `HELP` | Request concise command summary (replied via `INFO` lines) |
| `MAP` | Request a live ASCII skyline view (replied via `INFO` lines) |
| `STATUS` | Request round, active turn, wind, score, and remaining turn clock (`INFO`) |
| `PING` | Keepalive check (server replies `PONG`) |
| `WATCH` | Switch to read-only spectator mode before seating (if seats are open) |
| `QUIT` | Leave; the server replies `BYE` and closes |

## Rules

- Unknown commands, out-of-range numbers, lines over 120 bytes and non-printable bytes get `ERR` and are otherwise ignored. Telnet negotiation bytes (IAC sequences, `0xFF`) are discarded before line framing.
- A player who does not fire within 60 seconds of `TURN` forfeits the turn.
- Default host policy is loopback-only (see the README): peers whose address is not `127.0.0.1` or `::1` are closed before `HELLO`. `--lan` allows RFC1918 private addresses plus loopback; `--internet` accepts any peer and prints an explicit cleartext warning.
- Spectators receive all game-state broadcasts (`SKY`, `POS`, `WIND`, `TURN`, `SHOT`, `IMPACT`, `CRATER`, `SCORE`, `SAY`, `BYE`) and may send `MAP`, `HELP`, `PING`, or `QUIT`, but `FIRE` and `SAY` return `ERR`.
