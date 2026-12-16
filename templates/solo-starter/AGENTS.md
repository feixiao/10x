# Repo Rules

Single source of truth for all coding agents (OMP, Claude Code, Codex, Cursor, OpenCode).

## Commands (run narrowest scope first)
<!-- @lang:go -->
- Go unit + race: `go test -race -count=1 -run <TestRegex> ./<pkg>`
- Go lint: `golangci-lint run ./<pkg>/...`
<!-- @endlang -->
<!-- @lang:cpp -->
- C++ incremental build (ASan preset): `cmake --build build-asan --target <target> -j`
- C++ single test: `./build-asan/tests/<bin> --gtest_filter='<Suite.Case>'`
<!-- @endlang -->
<!-- @lang:rust -->
- Rust clippy & test: `cargo clippy --all-targets -- -D warnings && cargo test`
<!-- @endlang -->
<!-- @lang:python -->
- Python lint & format: `ruff check . && ruff format --check .`
- Python typecheck: `pyright` (or `mypy`)
- Python targeted test: `pytest -q <path/to/test_file.py>`
<!-- @endlang -->
<!-- @lang:frontend -->
- Frontend (TS) typecheck: `npx tsc --noEmit`
- Frontend (TS) lint & test: `npm run lint` / `npm test` (prefer single-file vitest/jest)
<!-- @endlang -->
<!-- @lang:android -->
- Android unit test: `./gradlew :<module>:testDebugUnitTest --tests '<fqcn.TestMethod>'`
- Android lint: `./gradlew :<module>:lintDebug` (plus `ktlintCheck` / `detekt` if configured)
<!-- @endlang -->
- Changed-scope verification: `./scripts/verify-changed.sh`

## Architecture & Invariants
<!-- @lang:go -->
- Go: every spawned goroutine must have an explicit exit path (`context.Context` or channel close), race-free state access, and no blocking IO while holding locks; wrap errors with `%w` (`errors.Is`/`errors.As`) and always `defer` close `resp.Body`/handles.
<!-- @endlang -->
<!-- @lang:cpp -->
- C/C++: prefer RAII; explicitly trace refcounts/free paths for raw handles (e.g. `AVFrame`/`AVPacket`, C callbacks, CGO boundaries), avoid per-packet heap allocations on hot paths, never return dangling `std::string_view`/`std::span`, and never throw C++ exceptions across C-ABI boundaries.
<!-- @endlang -->
<!-- @lang:rust -->
- Rust: propagate errors explicitly (no `.unwrap()`/`.expect()` in production paths without proven invariant), never block inside async executors, and never hold `std::sync::MutexGuard` across `.await`.
<!-- @endlang -->
<!-- @lang:python -->
- Python: annotate public APIs; never use bare `except:`, silent fallback defaults, or mutable default args; always close resources/sessions (`with`/`async with`) and propagate `asyncio.CancelledError`.
<!-- @endlang -->
<!-- @lang:frontend -->
- Frontend (TypeScript): write new code in strict TypeScript (no `any` / `as any` / `@ts-ignore` / `@ts-expect-error` without inline justification; prefer `unknown` + narrowing, and validate external/API JSON at boundaries instead of bare `as Type`); clean up effects/listeners/timers, guard async races (`AbortController`/stale checks), keep hook dependencies honest, and derive state instead of syncing via effects.
<!-- @endlang -->
<!-- @lang:android -->
- Android (Kotlin/Java): never block the main thread (dispatch disk/network/heavy work to `Dispatchers.IO`/`Default`); tie coroutines/listeners/observers to `viewModelScope`/`lifecycleScope` (`repeatOnLifecycle`) and never retain `Activity`/`View` `Context` past lifecycle; keep Compose UI state immutable/hoisted and preserve critical UI state via `SavedStateHandle`; protect reflective/serialized models from R8/ProGuard (`@Keep`/rules); for JNI/NDK, never cache `JNIEnv*` across threads and release local refs in loops.
<!-- @endlang -->
- Exported symbol, API/schema, or ABI change: find all callers via LSP/AST first and migrate callers + assertions in the same edit.
- Never swallow errors silently or weaken tests to pass; keep edits strictly scoped to the task.

## Verification Gate
- Run checks only after edits settle; paste the actual command and exit result when reporting pass.
- Bug fixes require red-to-green evidence (regression test observed failing on pre-fix code, then passing after fix).
- Never bypass hooks (`--no-verify`) or weaken gate/linter/threshold configs to pass; project-specific guards go in `scripts/arch-guards.sh` (or `scripts/arch-guards.d/`), invoked automatically by `./scripts/verify-changed.sh`.
- Before finishing, run `./scripts/verify-changed.sh` (or the narrowest test covering the change + callers).

## On-Demand Workflows (`.agents/skills/`)
- Unfamiliar module or call path: follow `.agents/skills/trace/SKILL.md` (`/trace`).
- Multi-file / stateful / protocol change: follow `.agents/skills/spec-change/SKILL.md` (`/spec-change`) before editing.
- Large change split into atomic slices for cheap-model execution: follow `.agents/skills/slice-exec/SKILL.md` (`/slice-exec`).
- Pre-commit diff, gate-tampering & fake-green audit: follow `.agents/skills/verify-diff/SKILL.md` (`/verify-diff`).
- Post-rework / weekly lesson harvest (`LESSONS.md`), 3-strike promotion & rule GC: follow `.agents/skills/retro/SKILL.md` (`/retro`).

## Project Specifics (preserved across `--force` / `--upgrade`)
<!-- @project-custom:start -->
<!-- Add 1-2 reference files, real runtime smoke/CLI command, and project-specific invariants here. -->
<!-- @project-custom:end -->
