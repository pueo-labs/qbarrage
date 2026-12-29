# Design

This document captures the game feel, visual direction, audio synthesis, deterministic world generation, AI opponent, and chapter layout for qbarrage. Every feature here is built in pure QB64-PE BASIC with zero external libraries or asset files.

## Architecture: magazine chapters

qbarrage preserves a strict seam between the printable offline listing and the network chapter:

| file | role | line limit | sockets |
|---|---|---|---|
| `QBARRAGE.BAS` | Type-in offline game (hot-seat and vs. AI) | <= 72 chars | forbidden |
| `STARTER.BAS` | Two-page first listing: hot-seat duel, 105 lines | <= 72 chars | forbidden |
| `steps/STEP1.BAS` to `STEP4.BAS` | The starter after each of four add-ons; the magazine prints only the differences | <= 72 chars | forbidden |
| `PROOF.BAS` | Magazine proofreader with known-answer test | <= 72 chars | forbidden |
| `NOCARRIER.BAS` | The cover-disk story game; not a type-in listing | none | forbidden |
| `NETPLAY.BAS` | Authoritative TCP host, headless server, and client | none | allowed |
| `AUDIT.BAS` | Language-rule and formatting auditor (tooling) | none | forbidden |
| `tools/typeset/` | Magazine listing typesetter (tooling) | n/a | n/a |

`QBARRAGE.BAS` stays compact and cleanly structured so a human can genuinely type it from printed pages and verify every line with `PROOF.BAS`.

## Visual design: warm phosphor CRT

- **Resolution:** 640x400 logical canvas rendered in 32-bit color (`_NEWIMAGE(640, 400, 32)`), double-buffered with `_DISPLAY` at 60 FPS (`_LIMIT 60`), smooth window scaling (`$RESIZE:SMOOTH`).
- **Palettes (switchable live with `P`):**
  - **P1 Green:** core `#38F86E`, bright `#B6FFCC`, mid `#18923E`, dim `#0B3819`, CRT black `#020904`.
  - **P3 Amber:** core `#FFB212`, bright `#FFE898`, mid `#A66608`, dim `#422704`, CRT black `#090501`.
  - No neon, no magenta, no rainbow gradients.
- **CRT treatment (pure BASIC drawing):**
  - Subtle scanlines (translucent dark horizontal bands every 2 rows, toggleable with `C`).
  - Multi-ring soft phosphor bloom around the spinning floppy, rooftop beacons, and detonation flash using layered translucent circles.
  - Phosphor persistence trail behind the in-flight floppy plus a faint ghost arc of each player's previous throw (toggleable with `G`) so players can read wind drift and refine their aim.
- **Living night skyline:**
  - Deterministic building heights, widths, stepped roofs, destructible rooftop water towers, whip antennas with blinking status LEDs, and a central rooftop windsock that bends and ripples with the live wind.
  - Warm lit office windows tracked on the skyline bitmap; windows caught inside a crater blast go permanently dark.
  - Background starfield and drifting wind streaks moving horizontally at speed proportional to wind acceleration `a_w`, making wind immediately legible without staring only at numbers.
- **Expressive rooftop sysops:**
  - Procedural pixel geometry on each rooftop: glowing CRT desk, sysop silhouette, articulated aiming arm that tracks the selected elevation angle, throw animation, victory celebration, and spark shower on hit.
- **Game feel:**
  - 4-frame rotating 5.25-inch floppy projectile.
  - Short hit-stop (3 frames) and decaying screen shake on impact.
  - Expanding phosphor shockwave ring, gravity-driven spark particles, and scorched crater rims.
  - Tasteful BBS and DOS status ticker (`DISK LOST IN DEEP SPACE (TRACK 81)`, `TRACK 0 ZEROED`, `MODEM LED FLICKERED`, `NO CARRIER`).

## Controls and modern ergonomics

Players can mix classic numeric precision with modern direct controls seamlessly:

- **Angle and power (numeric):** press `0`-`9` anytime during your turn to type an exact value directly, `Tab` to toggle focus between `[A]` and `[P]`, and `Backspace` to edit. A digit that no longer fits starts a new number, so typing 45 and then 30 gives 30.
- **Angle and power (arrows/WASD):** `Left`/`Right` (or `A`/`D`) and `Up`/`Down` (or `W`/`S`), hold `Shift` for 1-unit fine steps, or mouse wheel.
- **Mouse aim:** drag from the active rooftop to preview direction/power vector; release fires. A right-click cancels until you let go of the left button.
- **Fire:** `Space` or `Enter`.
- **Payload (Arsenal mode):** `Z` (360K standard), `X` (1.44M heavy), `V` (RAID 3-disk burst), `B` (ZIP elastic skipper).
- **View, help, and audio:** `P` (Green/Amber phosphor), `C` (scanlines), `G` (ghost trail), `M` (mute synth audio), `F` (full or reduced motion), `H` (quick-help overlay), `F11` (fullscreen).
- **Match:** `R` (rematch), `N` (new seed), `L` (save match transcript on match end), `Esc` (close help / return to title / quit). The game waits while the help box is open.

### Comfort and remembered choices

- **Reduced motion** (`F` or `--calm`) turns off screen shake, the hit pause, blast flash, shockwave, sparks, blinking lights, drifting streaks and the title demo. Wind stays readable from the gauge and the windsock. It never changes a match: same seed and throws, same result.
- Color, scanlines, ghost arcs, mute, motion, ruleset and opponent are remembered in `qbarrage.cfg`, a small text file next to the program. A missing or damaged line falls back to its default, and a disk that cannot be written does not stop the game. Command-line options apply to one run and are saved only if you then change a setting.

## Modes and payloads

1. **Classic mode (default):** pure `360K` standard floppies (`r = 12` px), best of 5 (first to 3 wins). Matches protocol v1 exactly.
2. **Arsenal mode (optional toggle):** adds tactical variety while keeping the same ballistics model:
   - `360K` Standard Floppy: `r = 12` px, unlimited.
   - `1.44M` Heavy Disk: `r = 18` px, 2 per match. Carves deep channels through tall towers.
   - `RAID` 3-Disk Burst: fires 3 small disks (`r = 8` px) at `theta - 4`, `theta`, `theta + 4` degrees, 1 per match. If a burst hits both rooftops, the thrower scores.
   - `ZIP` Skipper Disk: bounces once elastically (`e = 0.72`) off skyline terrain before detonating (`r = 14` px) on second impact, 1 per match.

## Deterministic match seeds

Rather than relying on platform-specific `RND`, qbarrage uses the portable 32-bit LCG specified in [docs/math.md](math.md) 1.8. In `QBARRAGE.BAS` a seed fixes the skyline, rooftop seats, lit windows and wind of every round of a match, whatever is thrown. The title screen shows the seed: press `E` to type one a friend gave you, or `S` for another. `NETPLAY.BAS` matches are also repeatable, but its simpler buildings give different skylines for the same seed.

## Procedural retro audio

All sound effects are generated mathematically in pure BASIC using `_SNDRAW` (sine sweeps, triangle arpeggios, and LFSR noise bursts with exponential decay envelopes):

- Modem handshake chirp on round start.
- Soft CRT tick on aim change.
- Pitch-swept floppy launch whoosh.
- Low-frequency thump plus filtered white-noise crackle on crater impact.
- Bright arpeggio when a round is won.

Audio fails gracefully (silent no-op) when muted or when no audio device is available.

## Built-in sysop AI (3 tiers)

The computer opponent computes an analytical solution using the wind-optimal angle formula in [docs/math.md](math.md) Section 1.4 and a closed-form power solver for target `(dx, dy)` (testing lofted angles if a tall building blocks the nominal arc). It then adds a deterministic-seed error term that shrinks each turn (`err_k = err_0 * decay^k`), creating a believable rival that visibly learns the wind:

- **300 BAUD (Novice):** wide initial aim error, slower convergence.
- **2400 BAUD (Rival):** balanced duel, dials in within 2 to 3 throws.
- **56K (Overclocked):** tight spread and skyline obstacle lofting.

When every arc is blocked, an opponent tries a new angle each turn and digs its way through.

## Network chapter (`NETPLAY.BAS`)

`NETPLAY.BAS` implements [docs/protocol.md](protocol.md) v1 over plain ASCII TCP with:

- **Loopback-only default accept policy:** verifies `_CONNECTIONADDRESS` immediately upon `_OPENCONNECTION` and drops non-loopback peers (`127.0.0.1` / `::1`) before sending `HELLO`.
- **Explicit opt-ins:** `--lan` (RFC1918 private ranges + loopback) and `--internet` (any peer), both printing a clear notice that the OS sees the port as open and traffic is cleartext.
- **Dedicated headless server (`--serve port`):** runs with `$CONSOLE` / text logging for automated matches, agent arenas, and telnet sessions, including optional `--vs-ai [1|2|3]` so one telnet player or AI agent can duel the built-in opponent.
- **Telnet ergonomics:** `HELP`, `MAP` (ASCII skyline over `INFO` lines), and `PING`/`PONG` make raw telnet play genuinely fun while keeping machine-parseable protocol lines completely clean.
- **Spectator support:** extra connections (or explicit `WATCH`) receive the live match feed as read-only observers.
- **Terminal client (`--join host:port`)** rebuilds the skyline from `SKY` and `CRATER`. Use `--ansi` for green or `--amber` for amber.

## NO CARRIER: the cover-disk game

`NOCARRIER.BAS` shares the setting and the language rule with the listing, and none of its code. The story is in [story.md](story.md), the numbers are in [math.md](math.md).

- **Rules are separate from pictures.** The first part of the file knows nothing about drawing, so `test/nocarrier_driver.bas` plays the real rules without a window. Chance that matters comes from a seeded generator; chance that only decorates uses `RND`.
- **Picture.** Sky, two rows of distant buildings, the rooftops and the light sprites are painted once in software and handed to the graphics card (`_COPYIMAGE` mode 33). Each frame moves and scales them, which gives the camera and the depth. Lines, text and panels are drawn on one transparent canvas on top. Faces are drawn at double size and halved by the card, which smooths their edges. See [phosphor-study.md](phosphor-study.md) for the layered rim-bevel, grounded roof-bounce, and cue-ordering measurements (`--baseline-art` restores the unlayered baseline for matched comparison).
- **Whatever is painted on the rooftop layer is solid.** Water towers and stairs can be hit because they are there, not because a second table says so.
- **Type.** The built-in 8x16 font, enlarged once with a corner-smoothing rule, so there is no font file.
- **Sound.** A 16-voice synthesizer feeds `_SNDRAW`. Each fight has a short generated tune; Mr. Tone has hold music.
- **Fairness.** The computer opponent uses the same throw as the player and adds an error that shrinks each turn. A lost fight can be retried at once; each loss adds 15 health and a longer preview, and makes the rival less accurate, up to six times. The card before the fight says so.
- **Calm motion** turns off shake, flash, zoom, rain and idle movement. It never changes a fight.
- **Keys.** Mouse or arrows aim, Shift is fine, click or Enter throws, 1 to 6 or the wheel pick a disk, A and D walk, R repeats the last aim, F fast-forwards, Esc pauses.
- **Save file.** `nocarrier.sav`, plain text next to the program. Every value is held to a sane range when it is read.
