# qbarrage

**Two rival sysops. Two rooftops. One night skyline, and a crate of dead floppies to throw.** qbarrage is an original artillery duel in 100% QB64-PE BASIC: set your angle, set your power, read the wind, and chew holes in the skyline until one of you goes offline. The whole offline game ships as a magazine-style type-in listing with a checksum on every line and a proofreader program, also in BASIC. An opt-in plain-text TCP mode lets a friend, or an agent, take the other rooftop.

```
> be BASIC
> made so anyone could program
> type 400 lines from a magazine
> one typo on line 2170
> mfw the proofreader says 2170
```

**Status: docs and research only.** No code and no listing yet.

## Why BASIC

For a generation of programmers the first game they ever played was one they typed in themselves, from a printed listing, with a checksum program to catch typos. The listing was the product: you could read every line of the game you were about to play. qbarrage is a love letter to that, built in QB64 Phoenix Edition, a modern compiler for the QuickBASIC dialect.

It is a clean-room homage to the artillery games that came with early PCs, especially a famous 1990 DOS one. No code, art, sound, characters, text or titles from any of them are used or consulted while writing it. No gorillas, no bananas. Here the throwers are sysops and the projectiles are floppies.

## Features (planned)

- Two players, hot-seat on one keyboard, or human against a simple built-in opponent.
- Angle, power, wind and gravity; buildings that lose chunks to every impact.
- Phosphor green or amber on black with a soft glow. No neon, no magenta.
- **The type-in edition.** `QBARRAGE.BAS` is laid out as a printed listing: numbered lines, at most 72 characters, each followed by a three-character proof code. `PROOF.BAS` reads your typed file and prints the code for every line, so you can find the line you fumbled. The math of the codes is in [docs/math.md](docs/math.md).
- **The network chapter.** `NETPLAY.BAS`, separate from the type-in core, adds a plain-text line protocol over TCP ([docs/protocol.md](docs/protocol.md)). Humans can play it from telnet or netcat, agents speak the same lines, and the server is authoritative.

## The language rule

> QB64-PE BASIC only. No C, no libraries, no DECLARE LIBRARY, no borrowed code.

- **Product:** `.bas` source only. No `DECLARE LIBRARY`, no inline C, no external DLLs or shared objects, no third-party BASIC code.
- **Compiler backend:** QB64-PE translates BASIC to C++ and builds it with the GNU C++ compiler ([QB64-PE README](https://github.com/QB64-Phoenix-Edition/QB64pe)). The source is pure BASIC; the C++ step is the compiler's business. The QB64-PE runtime is MIT-licensed, and binaries ship with its `licenses/` folder ([licenses](https://github.com/QB64-Phoenix-Edition/QB64pe/tree/main/licenses)).
- **Tooling, labeled as tooling:** the build script that invokes the QB64-PE compiler and the listing typesetter. `PROOF.BAS` is product, not tooling: it is part of the magazine.
- **Network:** only in `NETPLAY.BAS`, only for the game, and only when a player chooses to host or join. No telemetry, no lobby, no update checks, no outbound traffic except the connection the player asks for.

**Localhost, honestly.** QB64-PE's `_OPENHOST` takes only a port, and its runtime binds the listening socket to all interfaces (`INADDR_ANY` on Windows, a passive wildcard address elsewhere; see [docs/research.md](docs/research.md)). Pure BASIC therefore cannot bind to 127.0.0.1 only. qbarrage's default is a **loopback-only accept policy**: the host accepts a connection, checks the peer address with `_CONNECTIONADDRESS`, and closes anything that is not 127.0.0.1 before a single game byte is exchanged. LAN and internet play are explicit opt-ins. The host screen says plainly that the operating system sees the port as open while hosting, and that telnet-style play is cleartext.

## How it will run

```sh
qb64pe -x QBARRAGE.BAS -o qbarrage     # tooling: compile with QB64-PE
./qbarrage                             # hot-seat or versus the computer
./qbarrage --host 4000                 # loopback-only by default
telnet 127.0.0.1 4000                  # the other rooftop
```

Toolchain pin: QB64 Phoenix Edition v4.7.0 (released Sep 26, 2026, [release](https://github.com/QB64-Phoenix-Edition/QB64pe/releases/tag/v4.7.0-GLFW)).

## Docs

- [ROADMAP.md](ROADMAP.md), [PRINCIPLES.md](PRINCIPLES.md), [AGENTS.md](AGENTS.md)
- [docs/math.md](docs/math.md): ballistics with wind, why closed form beats Euler, tunneling bounds, craters, and the proof-code math.
- [docs/protocol.md](docs/protocol.md): the plain-text line protocol.
- [docs/research.md](docs/research.md): QB64-PE facts with sources.
- [docs/prior-art.md](docs/prior-art.md): what exists and what is new here.

## License

Apache License 2.0. See [LICENSE](LICENSE).
