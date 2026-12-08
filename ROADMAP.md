# Roadmap

Small stages, in order, each with an exit criterion that can be run. This is a plan, not a promise. All stages follow the language rule in the [README](README.md).

**CI.** No workflow is committed at the docs stage. When CI arrives it runs on the owner's private self-hosted runners with user-space installs only (QB64-PE unpacked and built under the runner user, no root, no system packages).

## Stage 0: docs and research (this commit)

**Exit:** the owner has reviewed the docs.

## Stage 1: language-rule auditor

- The first code milestone: `AUDIT.BAS`, a QB64-PE program that scans the tree and fails on any non-`.bas` product source, `DECLARE LIBRARY`, `$INCLUDE` of files outside the repo, references to `.h`, `.c`, `.dll` or `.so` files, and any `_OPENHOST`, `_OPENCLIENT` or `_OPENCONNECTION` outside `NETPLAY.BAS`. It also checks every line of `QBARRAGE.BAS` and `PROOF.BAS` is at most 72 characters.

**Exit:** the auditor passes on the tree and fails on four planted violations.

## Stage 2: the proofreader (first proof)

- `PROOF.BAS` implementing [docs/math.md](docs/math.md) Part 2, with its built-in known-answer test.
- A test listing with planted typos: one substitution, one adjacent swap, one dropped character, one dropped line.

**Exit:** the proofreader flags exactly the planted lines and the program code catches the dropped line.

## Stage 3: first playable

- `QBARRAGE.BAS` hot-seat duel: generated skyline, wind, closed-form throws, 4-connected collision walk, integer craters, scores, phosphor palette.

**Exit:** two people play a full match; a scripted check compares 20 logged throws with the closed-form values printed by a separate BASIC test program to within one pixel.

## Stage 4: the magazine

- Listing typesetter (tooling) that prints the listing with proof codes and the program code page.
- A person who has not seen the source types it from the printed pages and gets a working game. The errata are recorded.

**Exit:** one full type-in by a human with the proofreader catching every typo they made, documented.

## Stage 5: the network chapter

- `NETPLAY.BAS`: host and join, the line protocol in [docs/protocol.md](docs/protocol.md), loopback-only accept policy by default, LAN and internet opt-ins with plain warnings.

**Exit:** a match between the game client and a telnet session; a connection from a non-loopback address is closed before `HELLO` under default settings; malformed lines get `ERR` and never crash the server.

## Stage 6: the computer opponent

- Built-in opponent using the best-angle formula with a shrinking error term.

**Exit:** the opponent wins some and loses some against a scripted player over 50 rounds.

## Later

- Ask upstream whether `_OPENHOST` could accept a bind address, which would turn the loopback policy into a true loopback bind.
