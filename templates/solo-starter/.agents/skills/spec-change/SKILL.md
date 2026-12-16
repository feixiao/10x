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
   - Go: goroutine exit paths (`context.Context`/channel close), race-free state access, `%w` error wrapping, and `defer` resource cleanup (`resp.Body`/files).
<!-- @endlang -->
<!-- @lang:cpp -->
   - C/C++: RAII/refcount ownership, `string_view`/`span` lifetime, C-ABI/CGO boundaries (no exceptions across C-ABI), error-path cleanup, and hot-path allocation bounds.
<!-- @endlang -->
<!-- @lang:rust -->
   - Rust: explicit error propagation (no unguarded `.unwrap()`/`.expect()`), ownership/`Send`/`Sync`, no `std::sync::MutexGuard` across `.await`, and non-blocking async paths.
<!-- @endlang -->
<!-- @lang:python -->
   - Python: public type annotations, `with`/`async with` resource cleanup, and `asyncio.CancelledError` propagation.
<!-- @endlang -->
<!-- @lang:frontend -->
   - Frontend (TS): strict TypeScript contracts (validate external/API payloads at boundaries, no unguarded `any`/casts), effect/listener/timer cleanup, `AbortController`/stale-async guards, honest hook deps, and derived state.
<!-- @endlang -->
<!-- @lang:android -->
   - Android: main-thread safety, lifecycle-bound coroutines/observers (no `GlobalScope` or leaked `Context`), Compose state hoisting/immutability, `SavedStateHandle`/process-death state, R8/ProGuard keep rules for serialized models, and JNI/NDK ref lifecycle.
<!-- @endlang -->
3. Define **2-3 explicit negative cases** (inputs, states, or failure paths that must reject, stay idempotent, or trigger no side effects). When introducing or modifying cross-layer entities or state machines, pin their canonical **domain terms / enum values** across storage, API, and UI so naming does not drift.
4. Define the exact red-to-green verification commands (narrowest test/lint/typecheck covering the change + edge cases).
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
   - Frontend (TS): `tsc --noEmit` (or `vue-tsc --noEmit`), `biome`/`eslint`, and targeted `vitest`/`jest` (plus browser check for UI changes).
<!-- @endlang -->
<!-- @lang:android -->
   - Android: `./gradlew :<module>:testDebugUnitTest --tests '<TestFilter>'` and `./gradlew :<module>:lintDebug` (plus `ktlint`/`detekt` if configured).
<!-- @endlang -->

## Output Format
- **Goal**: 1 sentence.
- **Files & changes**: `path` -> concrete symbol/behavior delta.
- **Non-goals**: what stays untouched.
- **Negative cases**: 2-3 inputs/states that must fail, reject, stay idempotent, or avoid side effects.
- **Domain terms / states** *(if applicable)*: canonical names/enums pinned across layers.
- **Risks & invariants**: concurrency, lifetime, hot-path allocs, failure modes.
- **Verification**: exact commands to run after the last edit.
