---
name: verify-diff
description: Verify changed code and audit the git diff for fake-green tests, type/error escapes, concurrency/lifecycle bugs, and missed callers. Use before committing or after finishing an implementation.
---

Run deterministic verification on the current diff, then audit the diff skeptically.

## Steps
1. Inspect `git status -s` and `git diff` to list every modified file and changed behavior.
2. Run `./scripts/verify-changed.sh` (or the narrowest command covering the changed code + callers) plus any edge-case repro named in the task.
3. Audit the diff against this checklist:
   - **Fake-green & escapes**: weakened assertions, skipped tests, swallowed errors, lint/type suppressions without justification, or mocks hiding real behavior.
<!-- @lang:go -->
     - Go: `t.Skip`, `_ = err`, `//nolint`, unclosed defer/unlock on early return, goroutine leaks, or slice aliasing races.
<!-- @endlang -->
<!-- @lang:cpp -->
     - C/C++: `GTEST_SKIP`, `#pragma ... diagnostic ignored`, raw pointer/refcount leaks (`AVFrame`/`AVPacket`), missing unlock on early return, or hot-path heap allocations.
<!-- @endlang -->
<!-- @lang:rust -->
     - Rust: `#[ignore]`, `#[allow(...)]`, new `.unwrap()`/`.expect()` in production paths, `unsafe` without safety invariant, or blocking inside async.
<!-- @endlang -->
<!-- @lang:python -->
     - Python: `pytest.mark.skip`, bare `except:`, `# type: ignore` / `# noqa`, unclosed files/sessions, mutable default args, or swallowed `asyncio.CancelledError`.
<!-- @endlang -->
<!-- @lang:frontend -->
     - Frontend: `.skip` / `.only`, `as any` / `@ts-ignore` / `eslint-disable`, missing effect/listener/`AbortController` cleanup, stale async races, or leftover `console.log`.
<!-- @endlang -->
   - **Missed callers & contracts**: changed return value, error/API schema, type/struct zero-value, or exported signature without updating all callers/tests.
   - **Scope creep**: unrelated refactors, leftover debug logs, or throwaway files.

## Output
- **Commands run**: exact command + pass/fail summary (no fabricated output).
- **Findings**: concrete `file:line` issues ordered by severity, or `Clean` if none.
