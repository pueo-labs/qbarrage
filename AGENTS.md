# qbarrage

An original artillery duel in 100% QB64-PE BASIC, shipped as a checksummed type-in listing with a BASIC proofreader, plus an opt-in plain-text TCP mode for humans and agents. See [README.md](README.md) and [ROADMAP.md](ROADMAP.md).

## Layout and seams
- Product: `STARTER.BAS` (two-page first listing), `steps/` (add-ons for it, each a complete program), `QBARRAGE.BAS` (type-in core, no network), `PROOF.BAS` (proofreader), `NOCARRIER.BAS` (story game, offline, not a type-in listing), `NETPLAY.BAS` (network chapter, the only file allowed to open sockets).
- Tests: `test/` (BASIC test programs and planted-typo listings).
- Tooling: `build.sh` (QB64-PE compiler invocation), `tools/typeset/` (listing typesetter), `AUDIT.BAS` (language-rule auditor).
- Sources of truth: `README.md`, `ROADMAP.md`, `docs/math.md`, `docs/protocol.md`, `docs/research.md`, `docs/story.md`. Source and tests outrank prose.
- Agent scratch directory: `.agents/` (gitignored).

<!-- agent-baseline v1. Shared across repositories. Edit the canonical copy, not this block. -->
## Working agreements

### Start tidy, stop tidy
Work here may come from several agent tools, and sessions can end partway through a task.
- **Check first.** Before new work, run `git fetch --prune`, then check `git worktree list`, local and remote branches, and open PRs. Finish, merge or park leftover work instead of starting a parallel attempt. Squash merges hide merged work from ancestry, so check PR state, not only `git branch --merged`.
- **Checkpoint and hand off.** Commit and push at meaningful checkpoints. Before stopping, leave a short handoff note in the PR or commit message saying what is done and what is next.
- **Keep the tree clean.** Fixtures, scratch scripts, logs and generated output go only in the designated test or temp locations or this repository's gitignored agent scratch directory. Remove scratch artifacts before finishing.
- **Leave no orphans.** Merge promptly, delete merged branches, and close finished PRs and issues. Remove a worktree or branch only once its work is merged or pushed, never with `--force`. Run `git worktree prune` for entries whose directories are gone.
- **Goal state.** One `main` with CI passing. Never leave `main` red or work stranded on a side branch.
- **Ask when unclear.** If it is unclear whether leftover work should be finished, kept or removed, stop and ask instead of guessing.

### Evidence over assertion
- Done means the repository's own checks pass on the exact revision and the evidence matches the claim: a test, a smoke run, a measurement. Say which commands ran and what they showed.
- The author of a change never certifies its own work. Tests you wrote or changed are judged by CI or an independent reviewer, not by your summary.
- Never weaken, skip or delete a check, test or lint rule to get green. Fix the root cause, or stop and report.

### Stay current
- Use the latest stable release of dependencies, toolchains, actions and base images. Pins and lockfiles exist for reproducibility and are bumped by automation; they are never a reason to stay on an old version.
- Never downgrade or pin back to make CI pass. A hold needs a reason, a linked upstream issue and an expiry date, and is tracked as debt.
- Fix security advisories by updating.

### Privacy, spend and CI
- Privacy first: no telemetry, analytics or phone-home code. Network calls only for the product's stated purpose.
- No paid service calls, cloud resources or new spend without the owner's explicit approval. Add a dependency only with a stated need.
- Private repositories run CI only on the self-hosted runners, with no hosted fallback. Public repositories never use self-hosted runners.
- Never cancel CI runs, and never set `cancel-in-progress: true`.

### Writing and attribution
- No AI or tool attribution anywhere: no `Co-authored-by` trailer naming a tool, model or bot, no "Generated with" lines, and no tool names as credit in commits, PRs, issues, release notes, comments or docs.
- No em dashes, en dashes or emoji in anything written to the repository or forge.
- Instruction files name no individuals. Say "the owner" or "the maintainer".
<!-- end agent-baseline v1 -->

## Verify
From Stage 1, the build script compiles every program with the pinned QB64-PE and runs `AUDIT.BAS` and the test programs. Toolchain versions are pinned in the README. Do not restate them here.

## Repository gates
- **Language rule:** QB64-PE BASIC only. No `DECLARE LIBRARY`, no C or C++ files, no external libraries, no third-party BASIC code.
- **Clean room:** never paste, read while writing, or paraphrase code, art, sound or text from any existing artillery game. No gorillas, no bananas, no borrowed titles.
- **Type-in core stays offline:** sockets only in `NETPLAY.BAS`. `STARTER.BAS`, `steps/`, `QBARRAGE.BAS` and `PROOF.BAS` lines stay at or under 72 characters.
- **Network:** loopback-only accept policy by default; LAN and internet are explicit opt-ins; no telemetry, lobby or update checks.
- **Math changes:** any change to ballistics constants, collision or proof codes updates `docs/math.md` in the same PR.
- **Look:** green or amber on black. No neon, no magenta.

## Deeper docs
- [README.md](README.md), [ROADMAP.md](ROADMAP.md), [PRINCIPLES.md](PRINCIPLES.md)
- [docs/math.md](docs/math.md), [docs/protocol.md](docs/protocol.md)
- [docs/research.md](docs/research.md), [docs/prior-art.md](docs/prior-art.md)
