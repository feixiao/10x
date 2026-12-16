---
name: init-solo-starter
description: Initialize a repository with 10x solo-starter rules (AGENTS.md, CLAUDE.md, Cursor adapter), skills (trace, spec-change, verify-diff, retro), and git/editor hooks tailored to the repo's tech stack.
disable-model-invocation: true
---

Initialize the current repository with the `10x/templates/solo-starter` engineering scaffold, adapted to its actual tech stack.

## Steps
1. **Inspect target repo**:
   - Check root and direct subdirectory manifests (`go.mod`, `CMakeLists.txt`, `CMakePresets.json`, `BUILD.gn`, `Cargo.toml`, `pyproject.toml`, `requirements.txt`, `package.json`, `tsconfig.json`, `AndroidManifest.xml`, `build.gradle(.kts)`) and existing build dirs (`build*`).
   - Check if `AGENTS.md`, `CLAUDE.md`, `.claude/`, `.agents/`, or `.githooks/` already exist; do NOT blindly overwrite existing customized files—merge or ask if conflicts exist.
2. **Install & trim scaffold by language**:
   - Prefer running the bundled script in this skill's directory (`assets/scripts/bootstrap-starter.sh` next to this `SKILL.md`; works offline, auto-detects languages by default, pass `--lang=...` to select explicitly, or `--upgrade` to refresh managed gates/scripts/skills without overwriting `AGENTS.md`/`REVIEW.md`):
     `bash "<skill-dir>/assets/scripts/bootstrap-starter.sh" [--lang=<langs>] [--upgrade]`
   - If the bundled `assets/` directory is absent, fall back to the remote bootstrap script:
     `curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- [--lang=<langs>] [--upgrade]`
   - This copies `templates/solo-starter`, trims `AGENTS.md`, `scripts/post-edit-check.sh`, `scripts/verify-changed.sh`, and `.agents/skills/*/SKILL.md` to the target languages, and runs `./scripts/init-hooks.sh`.
3. **Tailor repo specifics**:
   - If the C++ build directory is not `build-asan`, update `build-asan` in `AGENTS.md`, `scripts/post-edit-check.sh`, and `scripts/verify-changed.sh`.
   - Optionally add 1–2 existing representative files in `AGENTS.md` as reference implementations.
4. **Verify**:
   - Confirm `git config core.hooksPath` is `.githooks` and `.claude/skills` resolves to `.agents/skills`.
   - Report the active languages, added/updated files, and active verification commands.
