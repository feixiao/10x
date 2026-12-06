---
name: verify-diff
description: Verify changed code and audit the git diff for fake-green tests, type/error escapes, concurrency/lifecycle bugs, and missed callers. Use before committing or after finishing an implementation.
---

Run deterministic verification on the current diff, then audit the diff skeptically.

## Steps
1. Inspect `git status -s` and `git diff` to list every modified file and changed behavior.
2. Run `./scripts/verify-changed.sh` (or targeted `go test -race` / ASan GTest / `pytest` / `tsc --noEmit` + `vitest`/`jest`) plus any edge-case repro named in the task.
3. Audit the diff against this checklist:
   - **Fake-green & escapes**: weakened assertions, skipped tests (`t.Skip`, `GTEST_SKIP`, `pytest.mark.skip`, `.skip`), swallowed errors (`_ = err`, broad `catch`/`except`), type/lint escapes (`as any`, `@ts-ignore`, `# type: ignore`, `//nolint`), or mocks hiding real behavior.
   - **Missed callers & contracts**: changed return value, error/API schema, TS/Python type, struct zero-value, or C signature without updating all callers/tests.
   - **Concurrency, async & lifecycle**: missing unlock/defer/cleanup on early return; goroutine/thread/`asyncio` task leak; dangling pointer/slice alias or missing `AVFrame`/`AVPacket` unref (C/C++); missing effect/listener/`AbortController` cleanup or stale async race (Frontend); unclosed files/sessions or mutable default args (Python).
   - **Scope creep**: unrelated refactors, debug logs (`console.log`/`print`), or leftover throwaway files.

## Output
- **Commands run**: exact command + pass/fail summary (no fabricated output).
- **Findings**: concrete `file:line` issues ordered by severity, or `Clean` if none.
