---
name: spec-change
description: Draft a tight change contract (scope, invariants, callers, verification) and pause for approval before multi-file edits.
disable-model-invocation: true
---

Produce a concise change contract before modifying any file. Stop and wait for confirmation once the contract is printed.

## Steps
1. Identify all files to modify and all callers/tests affected by signature, protocol, or behavior changes.
2. State explicit invariants that must hold after the change:
   - API/schema/wire backward compatibility (or explicit breaking cutover).
<!-- @lang:go -->
   - Go: goroutine exit paths (`context.Context`/channel close), race-free state access, and error propagation.
<!-- @endlang -->
<!-- @lang:cpp -->
   - C/C++: RAII/refcount ownership, C-ABI/CGO boundaries, error-path cleanup, and hot-path allocation bounds.
<!-- @endlang -->
<!-- @lang:rust -->
   - Rust: explicit error propagation (no unguarded `.unwrap()`/`.expect()`), ownership/`Send`/`Sync`, and non-blocking async paths.
<!-- @endlang -->
<!-- @lang:python -->
   - Python: public type annotations, `with`/`async with` resource cleanup, and `asyncio.CancelledError` propagation.
<!-- @endlang -->
<!-- @lang:frontend -->
   - Frontend: strict TS contracts, effect/listener/timer cleanup, `AbortController`/stale-async guards, and derived state.
<!-- @endlang -->
3. Define the exact red-to-green verification commands (narrowest test/lint/typecheck covering the change + edge cases).
<!-- @lang:go -->
   - Go: `go test -race -count=1 -run <TestRegex> ./<pkg>` and `golangci-lint run ./<pkg>/...`.
<!-- @endlang -->
<!-- @lang:cpp -->
   - C/C++: incremental ASan/TSan build + targeted GTest/CTest filter.
<!-- @endlang -->
<!-- @lang:rust -->
   - Rust: `cargo clippy --all-targets -- -D warnings` and targeted `cargo test`.
<!-- @endlang -->
<!-- @lang:python -->
   - Python: `ruff check`, `pyright`/`mypy`, and targeted `pytest -q <test_file.py>`.
<!-- @endlang -->
<!-- @lang:frontend -->
   - Frontend: `tsc --noEmit`, `biome`/`eslint`, and targeted `vitest`/`jest` (plus browser check for UI changes).
<!-- @endlang -->

## Output Format
- **Goal**: 1 sentence.
- **Files & changes**: `path` -> concrete symbol/behavior delta.
- **Non-goals**: what stays untouched.
- **Risks & invariants**: concurrency, lifetime, hot-path allocs, failure modes.
- **Verification**: exact commands to run after the last edit.
