# QB64-PE research

Facts read from the linked primary sources on Dec 7, 2026 (PT), with the release and TCP sections rechecked on Dec 21, 2026.

## Release

- Latest release: v4.8.1, published Dec 19, 2026, not a prerelease ([GitHub releases](https://github.com/QB64-Phoenix-Edition/QB64pe/releases)).
- v4.8.0 introduced incremental compilation. When two programs compile within the clock resolution `make` uses, the second executable can contain the first program ([issue 848](https://github.com/QB64-Phoenix-Edition/QB64pe/issues/848), open; [pull request 851](https://github.com/QB64-Phoenix-Edition/QB64pe/pull/851), open). Deleting `internal/temp*/qbx.o` before compiling avoids it.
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

In the QB64-PE runtime at commit `0ea934b` (main, Dec 7, 2026), and unchanged in the v4.8.1 release source, `tcp_host_open` in `internal/c/libqb.cpp` binds the listening socket to `INADDR_ANY` on Windows ("any local address will do") and uses `getaddrinfo(NULL, port)` with `AI_PASSIVE` on Unix-like systems, which yields the wildcard address ([libqb.cpp](https://github.com/QB64-Phoenix-Edition/QB64pe/blob/0ea934b3ef7d15ecee9172cc19c586b77586fb1c/internal/c/libqb.cpp#L21181-L21245)). Since `_OPENHOST` passes only a port, a pure-BASIC program cannot restrict the listening address. qbarrage's response is the loopback-only accept policy in the README, and a later upstream request.

## Frame pacing

`_LIMIT 60` appears in the wiki's own HTTP download example as a loop rate limiter ([_OPENCLIENT](https://qb64phoenix.com/qb64wiki/index.php/OPENCLIENT)). The game loop runs at 60 frames per second this way.

## Verified empirically

Tested locally against the official v4.7.0-GLFW release binary; the build and test suites were rerun on v4.8.1:

- **Headless CLI builds:** `$CONSOLE:ONLY` compiles console-only binaries that print directly to stdout and return integer exit codes via `SYSTEM n`.
- **Working directory behavior:** on startup, `_CWD$` defaults to the executable's directory, whereas `_STARTDIR$` returns the caller's working directory. CLI tools (`AUDIT.BAS`, `PROOF.BAS`, `NETPLAY.BAS`) call `CHDIR _STARTDIR$` immediately so relative file arguments resolve from the caller's directory.
- **Argument parsing:** `_COMMANDCOUNT` and `COMMAND$(i)` split arguments including quoted strings.
- **Directory enumeration:** `_FILES$(path)` enumerates files and subdirectories (directories end with a path separator `\` or `/`, and include `.` and `..`). Because `_FILES$` holds internal iterator state, recursive walkers collect child entries into an array before recursing.
- **Compiler CLI:** `qb64pe -x -w <source.bas> -o <output>` builds silently from the command line without opening the IDE or compiler progress window.
- **32-bit phosphor rendering & audio:** `_NEWIMAGE(640, 400, 32)` with `_DISPLAY`, `_RGBA32`, `_BLEND`, `$RESIZE:SMOOTH`, and `_SNDRAW` provide double-buffered true-color phosphor bloom, scanlines, and procedural sound synthesis with zero external assets.

## Remaining open items

- Confirm whether the QB64-PE IDE's auto-formatting ever alters characters inside string literals (the proof-code normalization assumes it does not).
- Upstream feature inquiry: adding an optional bind address to `_OPENHOST` so loopback-only accept can become a true loopback bind.

## The starter listing in a browser

Tried on Dec 21, 2026 with [QBJS](https://github.com/boxgaming/qbjs) commit `68a2a73`, a separate MIT-licensed project that runs a QBasic dialect in the browser. The unmodified `STARTER.BAS` was exported as a page and played in headless Edge with typed throws.

- The first version compiled and drew correctly but played wrongly. QBJS `POINT` finds no color at a fractional position, so floppies flew through buildings; QB64-PE rounds the position. `_LIMIT 240` ran about four times too slowly, because the browser loop reached only about 60 passes a second.
- `STARTER.BAS` now reads `POINT(INT(x), INT(y))` and waits once every four steps. The same text then hit buildings, left craters and flew at the right speed in both.
- Sound, a whole match, phones and other browsers remain unchecked.
- `QBARRAGE.BAS` is not a candidate: the [keyword list](https://raw.githubusercontent.com/wiki/boxgaming/qbjs/Supported-Keywords.md) lacks `_SNDRAW`, `_BLEND` and `_INTEGER64`.

Use QBJS for the starter. Use QB64-PE for the add-ons and magazine experiments.

### The two-engine check

The [Linux CI job](https://github.com/pueo-labs/qbarrage/actions/workflows/ci.yml) runs [the browser check](../test/qbjs_starter.mjs) after the native build. Both engines must print the same PASS line for five crater positions, wins for both players across twelve cities and a zero-power own goal. Each engine builds its own cities. Each add-on also runs a [lit-wall test](../test/lamp_driver.bas). The driver also runs with the old `POINT(x, y)` restored in a generated copy. QB64-PE must still pass. QBJS must miss all five craters. The reported landing of 13 means the search returned -1 and the driver added the radius of 14.

The shared driver replaces interactive play and removes waits. The browser variant sends BASIC output to the page, drops the screenshot option, coerces QBJS's unassigned numeric return (`null`) to zero for the miss check and recognizes crater pixels within one red level of the night color. This accounts for canvas smoothing. The 2.5 pixel landing tolerance stays the same. This checks the routines, leaving input and timing to manual play.

To repeat on Linux, run `bash build.sh` and then `node test/qbjs_starter.mjs` with Chrome and curl installed. Set `CHROME` if the executable has another name. The script fetches four JavaScript files from [QBJS 8930229](https://github.com/boxgaming/qbjs/commit/89302297f98e492c32c35c1b9a970790483fb274), checks their SHA-256 digests and discards the temporary files and browser profile. Nothing is bundled or hosted. Review upstream changes and rerun both controls when updating the revision and hashes. The live site may differ.

### Why an empty crater stopped the next throw

In all four add-ons a floppy used to stop at any color other than night or trail. Browser canvas smoothing left intermediate colors behind when the bright disc was erased. In a flat test city a throw at 45 degrees and power 100 stopped at x = 149 on the edge of an erased disc. Checking for the three solid colors directly let the same throw reach the lit wall at x = 300 and make a hole. The test checks that hole in every add-on. Interactive keys, matching city numbers across engines and the computer opponent still need separate browser checks.

### Browser probes on Dec 26, 2026

These additional driver probes used the same pin in headless Chrome on Windows. Browser CI now covers the starter, the fractional lookup control and all four add-ons. The five magazine edits remain manual experiments.

| Listing or magazine edit | Observed result |
| --- | --- |
| `STARTER.BAS` | All three checks passed. |
| `STEP1.BAS`, `STEP2.BAS`, `STEP3.BAS`, `STEP4.BAS` | Before the fix neither player won in any city. With explicit solid colors each listing passed five landings, 24 wins, the own goal and the lit-wall test. |
| Gravity 80 | At power 70 all five predicted landings are off screen. With power 45 the 60 degree crater missed the tolerance by 0.06 pixels. |
| Gust 0 | The dropped floppy missed its own roof. |
| Blast 40 | All three checks passed with the crater measurement using the new radius. |
| Amber ink | The 40 degree crater measured 418 against 415.36 predicted, just outside tolerance. |
| Keep the last thrower after a win | Testing the edited line after each flat-city miss kept player one on all five misses. QBJS's unassigned return fails the edit's `loser = 0` test. |
