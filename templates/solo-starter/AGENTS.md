# Repo Rules

Single source of truth for all coding agents (OMP, Claude Code, Codex, Cursor, OpenCode, Aider).

## Commands (run narrowest scope first)
- Go unit + race: `go test -race -count=1 -run <TestRegex> ./<pkg>`
- Go lint: `golangci-lint run ./<pkg>/...`
- C++ incremental build (ASan preset): `cmake --build build-asan --target <target> -j`
- C++ single test: `./build-asan/tests/<bin> --gtest_filter='<Suite.Case>'`
- Changed-scope verification: `./scripts/verify-changed.sh`

## Architecture & Invariants
- Preserve ownership and lifetime boundaries:
  - C/C++: prefer RAII; explicitly trace refcounts/free paths for raw handles (e.g. `AVFrame`/`AVPacket`, C callbacks, CGO boundaries).
  - Go: every spawned goroutine must have an explicit exit path (`context.Context` or channel close) and race-free state access.
- Hot path (media pipeline, packet loop, RPC codec): avoid per-packet heap allocations and lock contention unless benchmarked.
- Exported symbol or proto/C-ABI change: find all callers via LSP/AST first and migrate callers + assertions in the same edit.
- Keep edits strictly scoped to the task; leave unrelated code, comments, and formatting untouched.

## Verification Gate
- Run checks only after edits settle; paste the actual command and exit result when reporting pass.
- Bug fixes start with a red reproduction (minimal test or repro command) before editing production code.
- Before finishing, run `./scripts/verify-changed.sh` (or the narrowest test covering the change + callers).

## On-Demand Workflows (`.agents/skills/`)
- Unfamiliar module or call path: follow `.agents/skills/trace/SKILL.md` (`/trace`).
- Multi-file / stateful / protocol change: follow `.agents/skills/spec-change/SKILL.md` (`/spec-change`) before editing.
- Pre-commit diff & fake-green audit: follow `.agents/skills/verify-diff/SKILL.md` (`/verify-diff`).
