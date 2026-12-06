# Repo Rules

Single source of truth for all coding agents (OMP, Claude Code, Codex, Cursor, OpenCode, Aider).

## Commands (run narrowest scope first)
- Go unit + race: `go test -race -count=1 -run <TestRegex> ./<pkg>`
- Go lint: `golangci-lint run ./<pkg>/...`
- C++ incremental build (ASan preset): `cmake --build build-asan --target <target> -j`
- C++ single test: `./build-asan/tests/<bin> --gtest_filter='<Suite.Case>'`
- Python lint/type/test: `ruff check . && pyright && pytest -q <test_file.py>`
- Frontend type/lint/test: `npx tsc --noEmit` / `npm run lint` / `npm test`
- Changed-scope verification: `./scripts/verify-changed.sh`

## Architecture & Invariants
- Preserve ownership, concurrency, and error semantics:
  - C/C++: prefer RAII; explicitly trace refcounts/free paths for raw handles (e.g. `AVFrame`/`AVPacket`, C callbacks, CGO boundaries) and avoid per-packet heap allocations on hot paths.
  - Go: every spawned goroutine must have an explicit exit path (`context.Context` or channel close), race-free state access, and no blocking IO while holding locks.
  - Python: annotate public APIs; no bare `except:`, silent fallback defaults, or mutable default args; close resources/sessions (`with`/`async with`) and propagate `asyncio.CancelledError`.
  - Frontend (TS/JS): keep strict types (no `as any` / `@ts-ignore` without inline justification); clean up effects/listeners/timers and guard async races (`AbortController`/stale checks); derive state instead of syncing via effects.
- Exported symbol, API/schema, or C-ABI change: find all callers via LSP/AST first and migrate callers + assertions in the same edit.
- Never swallow errors silently or weaken tests to pass; keep edits strictly scoped to the task.

## Verification Gate
- Run checks only after edits settle; paste the actual command and exit result when reporting pass.
- Bug fixes start with a red reproduction (minimal test or repro command) before editing production code.
- Before finishing, run `./scripts/verify-changed.sh` (or the narrowest test covering the change + callers).

## On-Demand Workflows (`.agents/skills/`)
- Unfamiliar module or call path: follow `.agents/skills/trace/SKILL.md` (`/trace`).
- Multi-file / stateful / protocol change: follow `.agents/skills/spec-change/SKILL.md` (`/spec-change`) before editing.
- Pre-commit diff & fake-green audit: follow `.agents/skills/verify-diff/SKILL.md` (`/verify-diff`).
