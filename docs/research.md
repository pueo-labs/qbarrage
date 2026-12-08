# QB64-PE research

Facts read from the linked primary sources on Dec 7, 2026 (PT).

## Release

- Latest release: v4.7.0-GLFW, published Sep 26, 2026, not a prerelease ([GitHub releases](https://github.com/QB64-Phoenix-Edition/QB64pe/releases)).
- QB64-PE "compiles native binaries for Windows (7 and up), Linux and macOS (Catalina and up)"; required packages include "the GNU C++ Compiler"; command-line compiles use `qb64pe -c yourfile.bas -o outputname`, and `-x` compiles without opening a separate compiler window ([README](https://github.com/QB64-Phoenix-Edition/QB64pe)).
- The repository ships a `licenses/` folder with the runtime license (`license_qb64.txt`) and third-party component licenses ([licenses](https://github.com/QB64-Phoenix-Edition/QB64pe/tree/main/licenses)).

## TCP networking

From the QB64-PE wiki:

- `_OPENHOST("TCP/IP:8080")` creates a listening host; a 0 handle means failure ([_OPENHOST](https://qb64phoenix.com/qb64wiki/index.php/OPENHOST)). The documented syntax has no bind address.
- `_OPENCONNECTION(hostHandle)` returns a handle for each new client ([_OPENCONNECTION](https://qb64phoenix.com/qb64wiki/index.php/OPENCONNECTION)).
- `_OPENCLIENT("TCP/IP:port:host")` connects as a client; `_OPENCLIENT("HTTP:url")` downloads a URL ([_OPENCLIENT](https://qb64phoenix.com/qb64wiki/index.php/OPENCLIENT)). qbarrage never uses the HTTP form.
- `_CONNECTIONADDRESS` on a connection handle returns `"TCP/IP:port:address"` with the client's IP address, which the docs suggest for logging or banning ([_CONNECTIONADDRESS](https://qb64phoenix.com/qb64wiki/index.php/CONNECTIONADDRESS)).
- `GET #` and `PUT #` on TCP handles stream raw bytes with no message boundaries: "Some messages get fragmented ... Your program MUST cater for these situations manually." ([PUT (TCP/IP)](https://qb64phoenix.com/qb64wiki/index.php/PUT_(TCP/IP_statement)), [GET (TCP/IP)](https://qb64phoenix.com/qb64wiki/index.php/GET_(TCP/IP_statement)))
- The pages read do not document UDP, TLS or WebSockets.

## Why the host cannot bind to loopback

In the QB64-PE runtime at commit `0ea934b` (main, Dec 7, 2026), `tcp_host_open` in `internal/c/libqb.cpp` binds the listening socket to `INADDR_ANY` on Windows ("any local address will do") and uses `getaddrinfo(NULL, port)` with `AI_PASSIVE` on Unix-like systems, which yields the wildcard address ([libqb.cpp](https://github.com/QB64-Phoenix-Edition/QB64pe/blob/0ea934b3ef7d15ecee9172cc19c586b77586fb1c/internal/c/libqb.cpp#L21181-L21245)). Since `_OPENHOST` passes only a port, a pure-BASIC program cannot restrict the listening address. qbarrage's response is the loopback-only accept policy in the README, and a later upstream request.

## Frame pacing

`_LIMIT 60` appears in the wiki's own HTTP download example as a loop rate limiter ([_OPENCLIENT](https://qb64phoenix.com/qb64wiki/index.php/OPENCLIENT)). The game loop runs at 60 frames per second this way; the exact semantics are confirmed in Stage 3.

## Unverified

- Screen modes, palette control and glow techniques in QB64-PE graphics: to be prototyped in Stage 3 before any look is promised beyond green or amber on black.
- Whether the QB64-PE editor's auto-formatting ever changes characters inside string literals (the proof-code normalization assumes it does not).
