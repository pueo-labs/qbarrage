# Example TCP Agent (`tools/example-agent`)

A minimal, zero-dependency reference agent speaking [docs/protocol.md](../../docs/protocol.md) v1 over plain TCP.

It queries `RULES` from the server to obtain the exact launch offset, hit box, splash radius, and physics constants, reconstructs the authoritative skyline from `SKY` and `CRATER` messages, applies the wind-optimal elevation and exact target power solver from [docs/math.md](../../docs/math.md), checks obstacle clearance, and fires over raw TCP.

## Run against a local server

Terminal 1 (server vs. built-in AI or a human on telnet):

```sh
./build/netplay --serve 4000 --vs-ai 2
```

Terminal 2 (reference agent):

```sh
node tools/example-agent/agent.mjs 127.0.0.1 4000 SOLVER-JS
```

Or pit the reference agent against a human on `telnet 127.0.0.1 4000` by omitting `--vs-ai`.
