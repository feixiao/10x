---
name: spec-change
description: Draft a tight change contract (scope, invariants, callers, verification) and pause for approval before multi-file edits.
disable-model-invocation: true
---

Produce a concise change contract before modifying any file. Stop and wait for confirmation once the contract is printed.

## Steps
1. Identify all files to modify and all callers/tests affected by signature, protocol, or behavior changes.
2. State explicit invariants that must hold after the change:
   - Concurrency/locking order and goroutine/thread lifecycle.
   - Memory/buffer ownership and error-path cleanup (C/C++/CGO).
   - Wire/ABI/config backward compatibility (or explicit breaking cutover).
3. Define the exact red-to-green verification commands (single test + `-race` or ASan/GTest filter + edge cases).

## Output Format
- **Goal**: 1 sentence.
- **Files & changes**: `path` -> concrete symbol/behavior delta.
- **Non-goals**: what stays untouched.
- **Risks & invariants**: concurrency, lifetime, hot-path allocs, failure modes.
- **Verification**: exact commands to run after the last edit.
