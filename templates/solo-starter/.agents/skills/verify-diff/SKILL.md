---
name: verify-diff
description: Verify changed Go/C++ code and audit the git diff for fake-green tests, race/lifetime bugs, and missed callers. Use before committing or after finishing an implementation.
---

Run deterministic verification on the current diff, then audit the diff skeptically.

## Steps
1. Inspect `git status -s` and `git diff` to list every modified file and changed behavior.
2. Run `./scripts/verify-changed.sh` (or targeted `go test -race` / GTest under ASan) plus any edge-case repro named in the task.
3. Audit the diff against this checklist:
   - **Fake-green checks**: weakened assertions, skipped tests, swallowed errors (`_ = err`, broad `catch(...)`), or mocks hiding the bug.
   - **Missed callers**: changed return value, error type, struct zero-value, or C signature without updating all callers/tests.
   - **Concurrency & lifetime**: missing unlock/defer on early return, goroutine/thread leak, dangling pointer/slice alias, missing `AVFrame`/`AVPacket` unref.
   - **Scope creep**: unrelated refactors, debug logs, or leftover throwaway files.

## Output
- **Commands run**: exact command + pass/fail summary (no fabricated output).
- **Findings**: concrete `file:line` issues ordered by severity, or `Clean` if none.
