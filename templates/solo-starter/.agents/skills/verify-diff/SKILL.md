---
name: verify-diff
description: Verify changed code and audit the git diff for fake-green tests, type/error escapes, concurrency/lifecycle bugs, and missed callers. Use before committing or after finishing an implementation.
---

Run deterministic verification on the current diff, then audit the diff skeptically.

- **Review isolation**: for trivial single-file edits, running `/verify-diff` in the current session is sufficient; for **multi-file, stateful, concurrency, security, or bugfix** changes, delegate the final diff audit to the fresh-context read-only `verifier` subagent (`.claude/agents/verifier.md`) so the authoring session does not review its own work with confirmation bias.

## Steps
1. Inspect `git status -s` and `git diff` to list every modified file and changed behavior.
2. Run `./scripts/verify-changed.sh` (or the narrowest command covering the changed code + callers) plus any edge-case repro named in the task.
3. **Bugfix revert-to-red check (anti-fake-green)**: if the diff fixes a bug and adds/updates a regression test:
   - Temporarily revert only the production fix file(s) (e.g. `git stash push -m "verify-red" -- <prod_files>`, or verify in a clean temp worktree if mixed hunks exist) while keeping the new/updated test.
   - Run the targeted regression test and confirm an explicit **FAIL** for the expected root cause.
   - Restore the production fix (`git stash pop`) and re-run to confirm **PASS**. Do not sign off a bugfix on green-only evidence.
4. Audit the diff against this checklist:
   - **Gate & threshold tampering (P0)**: unauthorized edits or deletions in `.githooks/*`, `.agents/skills/*`, `.claude/skills/*`, `.claude/agents/*`, `.claude/settings.json`, `.github/workflows/*`, `scripts/verify-changed.sh`, `scripts/post-edit-check.sh`, `scripts/arch-guards*`, `AGENTS.md`, linter/typecheck configs (`.clang-tidy`, `tsconfig.json`, `.golangci.*`, `ruff.toml`, `pyproject.toml`, `package.json` scripts), or raised size/timeout/lint thresholds justified by convenience comments.
   - **Fake-green & escapes**: weakened assertions, skipped tests, swallowed errors, lint/type suppressions without justification, or mocks hiding real behavior.
<!-- @lang:go -->
     - Go: `t.Skip`, `_ = err`, `//nolint`, unclosed `resp.Body`/defer/unlock on early return, goroutine leaks, or slice aliasing races.
<!-- @endlang -->
<!-- @lang:cpp -->
     - C/C++: `GTEST_SKIP`, `#pragma ... diagnostic ignored`, raw pointer/refcount leaks (`AVFrame`/`AVPacket`), dangling `string_view`/`span`, exceptions crossing C-ABI, missing unlock on early return, or hot-path heap allocations.
<!-- @endlang -->
<!-- @lang:rust -->
     - Rust: `#[ignore]`, `#[allow(...)]`, new `.unwrap()`/`.expect()` in production paths, `unsafe` without safety invariant, `std::sync::MutexGuard` held across `.await`, or blocking inside async.
<!-- @endlang -->
<!-- @lang:python -->
     - Python: `pytest.mark.skip`, bare `except:`, `# type: ignore` / `# noqa`, unclosed files/sessions, mutable default args, or swallowed `asyncio.CancelledError`.
<!-- @endlang -->
<!-- @lang:frontend -->
     - Frontend (TS): `.skip` / `.only`, `any` / `as any` / `@ts-ignore` / `@ts-expect-error` / `eslint-disable`, unchecked `as Type` on external JSON, suppressed hook deps, missing effect/listener/`AbortController` cleanup, stale async races, or leftover `console.log`.
<!-- @endlang -->
<!-- @lang:android -->
     - Android: `@Ignore`, `@Suppress` / `@SuppressLint` / `tools:ignore`, `runBlocking` or I/O on main thread, `GlobalScope`, leaked `Activity`/`View` `Context`, uncancelled collectors/listeners, missing R8 `@Keep` on serialized models, or swallowed `CancellationException`.
<!-- @endlang -->
   - **Missed callers & contracts**: changed return value, error/API schema, type/struct zero-value, or exported signature without updating all callers/tests.
   - **Omission & negation blindspots** (check what *should* have changed but didn't): sibling handlers, branches, or platform paths sharing the same invariant; companion config/schema/doc updates; and guards, preconditions, or validation checks silently removed by the diff.
   - **Scope creep**: unrelated refactors, leftover debug logs, or throwaway files.

## Output
- **Commands run**: exact command + pass/fail summary (no fabricated output).
- **Findings**: concrete `file:line` issues ordered by severity, or `Clean` if none.
