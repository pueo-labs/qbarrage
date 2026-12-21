# Principles

## Goals

1. **The listing is the product.** The offline game must be typeable from print: short lines, readable names, a proof code per line, and no sockets or heavy machinery in the core.
2. **Original through and through.** Mechanics are genre conventions (angle, power, wind, gravity, breakable terrain). Every name, sprite, sound, line of text and line of code is new. Nothing from any earlier artillery game is copied or consulted while writing.
3. **Exact, explainable physics.** Closed-form ballistics, integer craters, every constant documented in [docs/math.md](docs/math.md).
4. **Humans and agents on one path.** The network mode is a plain-text line protocol that a person can type and an agent can speak. No separate API.
5. **Private by default.** No network unless a player hosts or joins; loopback-only accept policy by default; no telemetry.
6. **Warm phosphor.** Green or amber on black with a soft glow. No neon, no magenta.
7. **Tasteful humor.** Sysop jokes, floppy jokes, busy-signal jokes. Nothing crude.

## Non-goals

- A remake, port or "restoration" of any existing game, or use of its title.
- Online lobbies, matchmaking, accounts, leaderboards or hosted servers.
- An MCP server or agent-specific endpoint.
- Encryption in the product; internet play is an informed opt-in, and the protected route uses separate, maintained software ([docs/remote-play.md](docs/remote-play.md)).
- Engines, asset pipelines or libraries. If BASIC cannot draw it, it is not drawn.
