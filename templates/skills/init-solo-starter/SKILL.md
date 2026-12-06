---
name: init-solo-starter
description: Initialize a repository with 10x solo-starter rules (AGENTS.md, CLAUDE.md, Cursor/Aider adapters), skills (trace, spec-change, verify-diff), and git/editor hooks tailored to the repo's tech stack.
disable-model-invocation: true
---

Initialize the current repository with the `10x/templates/solo-starter` engineering scaffold, adapted to its actual tech stack.

## Steps
1. **Inspect target repo**:
   - Check root manifests (`go.mod`, `CMakeLists.txt`, `CMakePresets.json`, `package.json`, `pyproject.toml`, `Cargo.toml`, `Makefile`) and existing build dirs (`build*`).
   - Check if `AGENTS.md`, `CLAUDE.md`, `.claude/`, `.agents/`, or `.githooks/` already exist; do NOT blindly overwrite existing customized files—merge or ask if conflicts exist.
2. **Copy scaffold**:
   - Copy `/Users/fx/wk/github/10x/templates/solo-starter/.` into the target repository root.
3. **Enable hooks & symlinks**:
   - Run `./scripts/init-hooks.sh` in the target repository root.
4. **Tailor to repo**:
   - Update `AGENTS.md` `## Commands` and `## Architecture & Invariants` to match the repo's actual stack (Go / C++ / Rust / Python / Frontend TS/JS/React/Vue) and remove irrelevant language entries.
   - If the C++ build directory is not `build-asan`, update `build-asan` in `AGENTS.md`, `scripts/post-edit-check.sh`, and `scripts/verify-changed.sh`.
   - Optionally add 1–2 existing representative files in `AGENTS.md` as reference implementations.
5. **Verify**:
   - Confirm `git config core.hooksPath` is `.githooks` and `.claude/skills` resolves to `.agents/skills`.
   - Report the added/updated files and active verification commands.
