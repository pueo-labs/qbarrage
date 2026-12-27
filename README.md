# qbarrage

**Two rival sysops. Two rooftops. One night skyline, and a crate of dead floppies to throw.** qbarrage is an original artillery duel in 100% QB64-PE BASIC: set your angle, set your power, read the wind, and chew holes in the skyline until one of you goes offline. The whole offline game ships as a magazine-style type-in listing with a checksum on every line and a proofreader program, also in BASIC. A story game on the "cover disk" shows how far the same language goes, and an opt-in plain-text TCP mode lets a friend, a telnet player, or an agent take the other rooftop.

```
> be BASIC
> made so anyone could program
> type the listing from a magazine
> one typo on line 217
> mfw the proofreader says 217
```

## NO CARRIER, the game on the cover disk

![The last fight, at sunrise, in amber](docs/screenshots/nocarrier-sunrise.png)

November 1994. The phone company has given nine people the same number, and whoever is still online at sunrise keeps it. You run a bulletin board with four users: your mom, a man who corrects people, someone who thinks you are a pizza place, and LURKER, who has never posted.

`NOCARRIER.BAS` is a second, bigger game in one BASIC file: eight rivals with terrible ideas and rules of their own, twelve upgrades, six kinds of disk, a daily run that is the same for everyone, and two-player duels. Every portrait, skyline, sound and song is made by the program. There are no libraries, no asset files and no network code. It is far too long to type in, which is why magazines had cover disks. The story notes, with spoilers, are in [docs/story.md](docs/story.md).

| Everyone has a reason | Your callers comment on everything |
|---|---|
| ![Doug, your former best friend](docs/screenshots/nocarrier-doug.png) | ![The message board after a fight](docs/screenshots/nocarrier-board.png) |

## The type-in game

Captured directly from `QBARRAGE.BAS` (zero external assets, pure BASIC drawing):

| P1 Phosphor Green (mid-duel RAID burst) | P3 Phosphor Amber (live palette switch) |
|---|---|
| ![qbarrage duel in P1 Phosphor Green](docs/screenshots/duel-green.png) | ![qbarrage duel in P3 Phosphor Amber](docs/screenshots/duel-amber.png) |

![qbarrage title screen over night skyline](docs/screenshots/title-green.png)

## Try the new pages from source

**One skyline, one throw.** Pick a [puzzle card](docs/puzzles.md) and try to hit the other rooftop on your first shot. When you have a guess, run the map locally. It checks all 9,100 choices without digging a single crater. Two cards have only one winning shot. Keep the answer key folded until everyone has tried.

**Type the starter.** After [building](#build-and-run), run `./build/proof --enter MYGAME.BAS listing/STARTER.chk` in a terminal. Type the first line without the printed number or code. Try leaving out the underscore. A mismatched line stays out of the file. Type *Q alone to pause and repeat the command to resume. Short codes can coincide, so still review the text.

| Correct a slip, then pause | Resume and finish the starter |
| --- | --- |
| ![PROOF refuses OPTION EXPLICIT and accepts OPTION _EXPLICIT on line 1](docs/screenshots/proof-entry.png) | ![PROOF verifies lines 1 to 103, catches NEXT rw on page 2 and passes after correction](docs/screenshots/proof-resume.png) |

Captured from the Windows console with scripted keystrokes in two sessions. The second session starts with 103 saved lines.

## Play it now

1. Download the archive for your system from the [latest release](https://github.com/pueo-labs/qbarrage/releases/latest): [Windows (x64)](https://github.com/pueo-labs/qbarrage/releases/latest/download/qbarrage-windows-x64.zip), [Linux (x64)](https://github.com/pueo-labs/qbarrage/releases/latest/download/qbarrage-linux-x64.tar.gz) or [macOS (Apple silicon)](https://github.com/pueo-labs/qbarrage/releases/latest/download/qbarrage-macos-arm64.tar.gz).
2. Unpack the whole archive. On Windows, double-click `nocarrier.exe` for the story game or `qbarrage.exe` for the classic duel. On Linux and macOS, open a terminal in the folder and type `./nocarrier` or `./qbarrage`. `PLAY.txt` has the keys, and help if your system objects.
3. In NO CARRIER, point with the mouse and click to throw. In the duel, type an angle, `Tab`, a power, and `Space`; `H` shows all the keys.

The programs are not signed, so Windows and macOS warn about them. Every archive is built by this repository's public CI from the source in it. You can check that with [`gh attestation verify FILE --repo pueo-labs/qbarrage`](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations), or [build it yourself](#build-and-run). Linux needs glibc 2.38 (Ubuntu 24.04, Debian 13, Fedora 39 or newer).

Would you rather type it in, as it was meant to be? [Print the magazine](https://github.com/pueo-labs/qbarrage/releases/latest/download/qbarrage-magazine.html) and start with Listing 1.

## Why BASIC

For a generation of programmers the first game they ever played was one they typed in themselves, from a printed listing, with a checksum program to catch typos. The listing was the product: you could read every line of the game you were about to play. qbarrage is a love letter to that tradition, built in QB64 Phoenix Edition, a modern compiler for the QuickBASIC dialect, bringing modern game feel, deterministic seeds, procedural synth audio, and telnet/agent netplay inside pure BASIC.

It is a clean-room homage to the artillery games that came with early PCs. No code, art, sound, characters, text or titles from any earlier game are used or consulted while writing it. No gorillas, no bananas. Here the throwers are sysops and the projectiles are floppies.

## Features

- **Exact, explainable physics:** closed-form parabolic flight with wind and gravity, a 4-connected pixel walk that no one-pixel wall can leak through, and reproducible integer disc craters ([docs/math.md](docs/math.md)).
- **Warm phosphor CRT look:** 640x400 32-bit renderer with live-switchable P1 Green or P3 Amber palettes, phosphor horizon haze, parallax background city silhouette, glowing crescent moon, cross-twinkle stars, optional scanlines, Art-Deco setbacks, destructible lit office windows, water towers, pulsing satellite dishes, blinking antennas, an animated rooftop windsock, expressive ducking/celebrating sysops, detailed 5.25-inch floppies, cooling fireballs, floating impact popups, oscilloscope console HUD (score LEDs, power bars, wind chevrons), block-pixel title banner with live attract mode, and previous-shot ghost arcs. No neon, no magenta.
- **Modern controls and modes:** hot-seat 2-player or vs. 3-tier built-in Sysop AI (`300 BAUD`, `2400 BAUD`, `56K`), unified numeric (`0-9` + `Tab`), arrow/WASD, and mouse drag-to-fire controls with a 4-dot live physics launch preview, in-game `H` quick help, match seeds you can share (`E` on the title screen: same seed, same skylines and winds), reduced motion (`F` or `--calm`), remembered settings, Match End telemetry card + `L` replay log export, procedural `_SNDRAW` retro synth audio, plus Classic (`360K`) and Arsenal (`360K`, `1.44M`, `RAID`, `ZIP` elastic skipper) rulesets ([docs/design.md](docs/design.md)).
- **A first listing in two pages:** `STARTER.BAS` is a complete two-player duel in 105 lines, with the same gravity and power scale as the big game and five one-line experiments in the magazine. Type it first. To try it without installing anything, paste it into [QBJS](https://qbjs.org), a separate project that runs BASIC in the browser ([which checks run in both engines](docs/research.md#the-starter-listing-in-a-browser)). CI also tests the throws in [all four add-ons](steps/) in both engines. Use QB64-PE for the full controls and computer opponent.
- **Add-ons that lead to the big game:** four one-page changes to the starter, 7 to 33 lines each: lit windows, city numbers, a computer that learns from its misses, and arrow-key aiming. Each leaves a complete game ([steps/](steps)). A map in the magazine then shows where the same six routines live in the full listing.
- **The type-in edition:** `QBARRAGE.BAS` and `PROOF.BAS` are formatted as a magazine listing with every line at most 72 characters, accompanied by a three-character proof code per line and a whole-program Fletcher-251 code. `PROOF.BAS` verifies your typed listing, names the page and row of a typo or a dropped or extra line, and prints page checkpoints to compare with the paper copy; the printable HTML magazine issue also includes an offline single-line and full-file diff proofreader plus P1 Green / P3 Amber / Paper switcher.
- **The network chapter:** `NETPLAY.BAS`, separate from the offline type-in core, adds an authoritative plain-text TCP server (`--serve`, `--vs-ai`, `--keep-alive`, `--log`, `WATCH`, `HELP`/`MAP`/`STATUS`), an ANSI phosphor terminal client (`--join --ansi` / `--amber`) with trajectory arc rendering, a spectator terminal (`--watch`), a built-in `--bot` client, an automated arena benchmark (`--bench`), and a zero-dependency reference agent in [tools/example-agent/](tools/example-agent/README.md) ([docs/protocol.md](docs/protocol.md), [docs/agent-guide.md](docs/agent-guide.md)).

## The language rule

> QB64-PE BASIC only. No C, no libraries, no DECLARE LIBRARY, no borrowed code.

- **Product:** `.bas` source only (`STARTER.BAS`, `QBARRAGE.BAS`, `PROOF.BAS`, `NOCARRIER.BAS`, `NETPLAY.BAS`). No `DECLARE LIBRARY`, no inline C, no external DLLs or shared objects, no third-party BASIC code.
- **Compiler backend:** QB64-PE translates BASIC to C++ and builds it with the GNU C++ compiler ([QB64-PE README](https://github.com/QB64-Phoenix-Edition/QB64pe)). The source is pure BASIC; the C++ step is the compiler's business. The QB64-PE runtime is MIT-licensed, and binaries ship with its `licenses/` folder ([licenses](https://github.com/QB64-Phoenix-Edition/QB64pe/tree/main/licenses)).
- **Tooling, labeled as tooling:** `build.sh` / `build.ps1` (compiler driver), `AUDIT.BAS` (language-rule auditor), and `tools/typeset/` (magazine listing typesetter). `PROOF.BAS` is product, not tooling: it is part of the magazine.
- **Network:** only in `NETPLAY.BAS`, only for the game, and only when a player chooses to host or join. No telemetry, no lobby, no update checks, no outbound traffic except the connection the player asks for.

**Localhost, honestly.** QB64-PE's `_OPENHOST` takes only a port, and its runtime binds the listening socket to all interfaces (`INADDR_ANY` on Windows, a passive wildcard address elsewhere; see [docs/research.md](docs/research.md)). Pure BASIC therefore cannot bind to `127.0.0.1` only. qbarrage's default is a **loopback-only accept policy**: the host accepts a connection, checks the peer address with `_CONNECTIONADDRESS`, and closes anything that is not `127.0.0.1` or `::1` before a single game byte is exchanged. `--lan` and `--internet` are explicit opt-ins. The host screen says plainly that the operating system sees the port as open while hosting, and that telnet-style play is cleartext. To play across the internet, use the tested encrypted route in [docs/remote-play.md](docs/remote-play.md).

## Build and run

```sh
./build.sh                             # compile all programs, audit, test, typeset
./build/starter                        # the two-page first listing
./build/nocarrier                      # the story game (--mute for silence)
./build/qbarrage                       # offline hot-seat or versus the computer
./build/proof QBARRAGE.BAS             # print the proof code of every typed line
./build/proof --enter MYGAME.BAS listing/STARTER.chk  # check each line on Return, *Q to pause
./build/proof --pages QBARRAGE.BAS     # one checkpoint per printed page
./build/proof --check QBARRAGE.BAS listing/QBARRAGE.chk  # find mistakes against the sheet
./build/netplay --serve 4000           # headless loopback-only TCP server
./build/netplay --join 127.0.0.1:4000 --ansi   # phosphor ANSI terminal client
./build/netplay --bench 300 --t1 2 --t2 3      # which opponent is stronger, and how sure
node tools/example-agent/agent.mjs 127.0.0.1 4000  # reference TCP agent
telnet 127.0.0.1 4000                  # or take the other rooftop from telnet
```

On Windows PowerShell, use `.\build.ps1`. On Linux, `build.sh` also plays the real window with key presses and a mouse if `Xvfb` and `xdotool` are installed; CI always does. The full check also needs Node.js 24 or later for the typesetter and the TCP tests; the BASIC programs themselves need only QB64-PE.

**macOS:** install Apple's command line tools (`xcode-select --install`), unpack `qb64pe_osx-4.8.1.tar.gz` from the release below, build the compiler once with `make OS=osx BUILD_QB64=y` in its folder (or run its `setup_osx.command`), then run `QB64PE=/path/to/qb64pe/qb64pe ./build.sh`. CI builds and tests every change on macOS, Linux and Windows. The CI runners have no one watching the window or listening, so graphics and sound on macOS are compiled but not checked by eye or ear.

Toolchain pin: QB64 Phoenix Edition v4.8.1 (released Dec 19, 2026, [release](https://github.com/QB64-Phoenix-Edition/QB64pe/releases/tag/v4.8.1)). That release can link the previous program when two compiles run back to back ([upstream issue 848](https://github.com/QB64-Phoenix-Edition/QB64pe/issues/848)); the build scripts delete the compiler's cached object first. If you compile by hand, delete `internal/temp/qbx.o` in the QB64-PE folder between programs.

## Docs

- [ROADMAP.md](ROADMAP.md), [PRINCIPLES.md](PRINCIPLES.md), [AGENTS.md](AGENTS.md)
- [docs/design.md](docs/design.md): phosphor CRT look, controls, payloads, procedural audio, AI tiers, and chapter seams.
- [docs/story.md](docs/story.md): the story of NO CARRIER, who is who, and what the jokes are about. Spoilers.
- [docs/math.md](docs/math.md): ballistics with wind, why closed form beats Euler, tunneling bounds, exact target solver, deterministic PRNG, craters, and proof-code math.
- [docs/protocol.md](docs/protocol.md): the plain-text TCP line protocol.
- [docs/agent-guide.md](docs/agent-guide.md): telnet, spectator, benchmark, and custom agent quickstart.
- [docs/remote-play.md](docs/remote-play.md): encrypted play across the internet with a stock TLS relay.
- [docs/research.md](docs/research.md): QB64-PE facts with sources.
- [docs/prior-art.md](docs/prior-art.md): what exists and what is new here.

## License

Apache License 2.0. See [LICENSE](LICENSE).
