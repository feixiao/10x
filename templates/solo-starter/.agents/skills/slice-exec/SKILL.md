---
name: slice-exec
description: Plan a large change with the current (strong) model as bounded atomic slices, execute each slice in a fresh low-cost context, then review the diff. Use for multi-slice or multi-session work.
disable-model-invocation: true
---

Turn one large change into independent, verifiable slices, then execute them one by one with the **narrowest possible context per slice**. The plan lives on disk; the executor never inherits chat history.

## Core rules
1. **Never switch models mid-conversation.** A model switch inside a long session forces a cold re-read of the whole context (6-11x the price of a warm turn). All model switches happen at **fresh-context boundaries**: a new subagent or a new session.
2. **The contract is the memory.** The executor sees only: this repo's `AGENTS.md` + the single slice file + the files the slice names. Never the full planning discussion.
3. **One slice = one commit.** A slice that fails verification twice is not retried in place: escalate (see Step 4).

## Steps

### 1. Plan (strong model, read-only)
1. Trace the real call path first (`/trace` or LSP/grep). Never plan against guessed APIs.
2. Decompose into 2-4 atomic slices. Each slice must:
   - touch a **disjoint file set** (two slices touching the same file are `[S]` sequential, never `[P]` parallel),
   - carry its own acceptance command,
   - fit a diff budget (default <= 150 lines; split anything larger).
3. Write the contract to disk before executing anything:
   - `tasks/<id>/spec.md` — goal, non-goals, invariants, acceptance commands.
   - `tasks/<id>/slices/NN-<slug>.md` — one file per slice, each with the fixed fields below.

Slice file template:
```markdown
# Slice NN: <title>  [P|S]  deps: <slice ids or "-">
## Files & symbols
- `path/to/file.ext:120-165` — <symbol/behavior delta, exact>
## Changes
- <concrete edits, new signatures, error contracts>
## Non-goals (do not touch)
- <files, public APIs, existing test assertions that must stay untouched>
## Invariants
- <concurrency/lifetime/compatibility rules the change must preserve>
## Acceptance
- `<exact verify command>` (must PASS before commit)
```

### 2. Execute (cheap model, fresh context per slice)
Start each slice in a **new session/subagent** (or a fresh worktree for parallel slices):
1. Read only: `AGENTS.md` + the one slice file + the files the slice names.
2. Implement exactly that slice. Scope creep is a contract violation: stop and report instead of "improving" adjacent code.
3. Run the slice's acceptance command. Red -> fix within the slice; still red twice -> stop.
4. Green -> run the repo's changed-scope gate (e.g. `./scripts/verify-changed.sh`), then commit the slice with its id in the message.

### 3. Review (strong model, diff-only)
After all slices land, review the **whole diff against the contract**, not each slice in isolation:
1. `/verify-diff` (gate-tampering, fake-green, missed-caller audit).
2. Check every slice's Non-goals and Invariants held: no weakened assertions, no swallowed errors, no scope creep.
3. Reject and return to Step 2 with a corrected slice file if any invariant broke.

### 4. Escalation ladder (do not let a weak executor spin)
- Failure 1 on a slice: feed the exact error + current diff back to the executor, one retry.
- Failure 2 on the same slice, or a fix introduces a regression: **stop and escalate** — re-plan the slice with the strong model (re-trace, tighten the contract, split further), or hand the slice to the strong model directly.
- Never let the executor retry a failing acceptance command more than twice, and never let it "fix" the gate/lint/test config to go green.

## Output
- **Plan**: slice list with `[P]/[S]` markers and dependency order.
- **Per slice**: files changed, acceptance command + result, commit id.
- **Final**: full-diff review verdict (Clean / findings with `file:line`).