# Review Instructions

## Passes
Run three passes and tag each finding with its pass:
- **Bugs**: logic errors, broken edge cases, race/resource leaks, subtle regressions.
- **Security**: injection, auth gaps, secrets or PII in logs/errors, unsafe shell/path handling.
- **Contract**: matches `AGENTS.md` invariants, all callers updated on API/schema changes, no weakened tests or gates.

## Severity
- **Important**: broken behavior, data/secret leak, concurrency/memory hazard, or weakened test/gate.
- **Nit**: style, naming, minor readability.

## Cap Nits
Report at most **5 nits** per review; summarize any remaining nits as a count.

## Do Not Report
- Generated files, lockfiles, vendored dependencies.
- Formatting, import order, or lint issues already enforced by `./scripts/verify-changed.sh` or CI.
