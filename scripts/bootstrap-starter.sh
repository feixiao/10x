#!/usr/bin/env bash
set -euo pipefail

# 一键将 10x/templates/solo-starter 接入任意项目，或初始化个人全局优质 Skills（支持 curl | bash）
# 用法:
#   项目级接入（默认，不污染业务项目）:
#     curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash
#   个人全局初始化（新机器一次，装 /init-solo-starter + 精选社区优质 Skills，默认设为按需调用）:
#     curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --install-skill [--with-frontend] [--no-community] [--force]

FORCE=0
INSTALL_SKILL=0
WITH_FRONTEND=0
NO_COMMUNITY=0
for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    --install-skill|--setup-global) INSTALL_SKILL=1 ;;
    --with-frontend) WITH_FRONTEND=1 ;;
    --no-community) NO_COMMUNITY=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: bootstrap-starter.sh [OPTIONS]
  (default)          Install solo-starter rules, 3 lightweight skills, and local gates into current repo
  --force            Overwrite existing files/skills
  --install-skill    Install global skills into ~/.agents/skills (alias: --setup-global)
  --with-frontend    With --install-skill: also install ui-ux-pro-max globally
  --no-community     With --install-skill: only install local /init-solo-starter (skip GitHub downloads)
EOF
      exit 0
      ;;
  esac
done

REPO_TARBALL="https://github.com/feixiao/10x/archive/refs/heads/main.tar.gz"
TMP_DIR=""
cleanup() { if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then rm -rf "$TMP_DIR"; fi; }
trap cleanup EXIT

ensure_tmp() {
  [[ -n "$TMP_DIR" ]] || TMP_DIR="$(mktemp -d)"
}

resolve_source() {
  local script_dir=""
  if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -d "$script_dir/../templates/solo-starter" ]]; then
      echo "$(cd "$script_dir/.." && pwd)"
      return
    fi
  fi
  if [[ -d "/Users/fx/wk/github/10x/templates/solo-starter" ]]; then
    echo "/Users/fx/wk/github/10x"
    return
  fi
  ensure_tmp
  echo "==> Downloading 10x templates..." >&2
  curl -fsSL "$REPO_TARBALL" | tar -xz -C "$TMP_DIR"
  echo "$TMP_DIR/10x-main"
}

mark_on_demand() {
  local skill_md="$1"
  [[ -f "$skill_md" ]] || return 0
  python3 - "$skill_md" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()
m = re.match(r"^---\r?\n(.*?)\r?\n---(\r?\n|$)", text, flags=re.S)
if not m:
    sys.exit(0)
fm = m.group(1)
if re.search(r"^disable-model-invocation\s*:", fm, flags=re.M):
    sys.exit(0)
updated = f"---\n{fm}\ndisable-model-invocation: true\n---{m.group(2)}{text[m.end():]}"
with open(path, "w", encoding="utf-8") as f:
    f.write(updated)
PY
}

install_github_skills() {
  local repo="$1"
  local branch="$2"
  local skill_base="$3"
  shift 3
  # 其余参数格式: "<src_subpath>:<skill_name>:<on_demand(1|0)>"

  local needed=()
  local spec dst_name dst_dir
  for spec in "$@"; do
    dst_name="$(printf '%s' "$spec" | cut -d: -f2)"
    dst_dir="$skill_base/$dst_name"
    if [[ -d "$dst_dir" && "$FORCE" -ne 1 ]]; then
      echo "[skip] $dst_name (already exists in $skill_base)"
    else
      needed+=("$spec")
    fi
  done
  [[ "${#needed[@]}" -gt 0 ]] || return 0

  ensure_tmp
  local repo_key="${repo//\//_}_${branch}"
  local extract_dir="$TMP_DIR/ext_$repo_key"
  mkdir -p "$extract_dir"
  echo "==> Fetching curated skills from github.com/$repo ($branch)..."
  if ! curl -fsSL "https://github.com/$repo/archive/refs/heads/$branch.tar.gz" | tar -xz -C "$extract_dir" --strip-components=1; then
    echo "[warn] Failed to fetch $repo ($branch); skipping its skills." >&2
    return 0
  fi

  local src_rel on_demand src_dir
  for spec in "${needed[@]}"; do
    src_rel="$(printf '%s' "$spec" | cut -d: -f1)"
    dst_name="$(printf '%s' "$spec" | cut -d: -f2)"
    on_demand="$(printf '%s' "$spec" | cut -d: -f3)"
    src_dir="$extract_dir/$src_rel"
    dst_dir="$skill_base/$dst_name"
    if [[ ! -d "$src_dir" ]]; then
      echo "[warn] Skill path not found in $repo: $src_rel" >&2
      continue
    fi
    rm -rf "$dst_dir"
    cp -R "$src_dir" "$dst_dir"
    if [[ "$on_demand" == "1" ]]; then
      mark_on_demand "$dst_dir/SKILL.md"
      echo "[add]  $dst_name -> $dst_dir (on-demand: /$dst_name)"
    else
      echo "[add]  $dst_name -> $dst_dir"
    fi
  done
}

SRC_ROOT="$(resolve_source)"

if [[ "$INSTALL_SKILL" -eq 1 ]]; then
  SKILL_BASE="$HOME/.agents/skills"
  [[ -d "$HOME/.agent/skills" ]] && SKILL_BASE="$HOME/.agent/skills"
  mkdir -p "$SKILL_BASE"
  rm -rf "$SKILL_BASE/init-solo-starter"
  cp -R "$SRC_ROOT/templates/skills/init-solo-starter" "$SKILL_BASE/init-solo-starter"
  echo "[add]  init-solo-starter -> $SKILL_BASE/init-solo-starter (on-demand: /init-solo-starter)"

  if [[ "$NO_COMMUNITY" -ne 1 ]]; then
    install_github_skills "obra/superpowers" "main" "$SKILL_BASE" \
      "skills/systematic-debugging:systematic-debugging:1" \
      "skills/test-driven-development:test-driven-development:1" \
      "skills/brainstorming:brainstorming:1"
    install_github_skills "OthmanAdi/planning-with-files" "master" "$SKILL_BASE" \
      "skills/planning-with-files:planning-with-files:1"
    if [[ "$WITH_FRONTEND" -eq 1 ]]; then
      install_github_skills "nextlevelbuilder/ui-ux-pro-max-skill" "main" "$SKILL_BASE" \
        ".claude/skills/ui-ux-pro-max:ui-ux-pro-max:1"
    fi
  fi

  if [[ ! -e "$HOME/.claude/skills" && ! -L "$HOME/.claude/skills" ]]; then
    mkdir -p "$HOME/.claude"
    ln -s "$SKILL_BASE" "$HOME/.claude/skills"
    echo "[link] $HOME/.claude/skills -> $SKILL_BASE"
  fi

  echo ""
  echo "Global skills ready in $SKILL_BASE (all curated skills set to on-demand /skill invocation)."
  echo "Use /init-solo-starter in any project, or invoke /systematic-debugging, /test-driven-development, /brainstorming, /planning-with-files as needed."
  exit 0
fi
TARGET_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
TPL_DIR="$SRC_ROOT/templates/solo-starter"

AGENTS_CREATED=0
while IFS= read -r -d '' src_file; do
  rel="${src_file#"$TPL_DIR/"}"
  dst="$TARGET_ROOT/$rel"
  mkdir -p "$(dirname "$dst")"
  if [[ -e "$dst" || -L "$dst" ]] && [[ "$FORCE" -ne 1 ]]; then
    echo "[skip] $rel (already exists)"
    continue
  fi
  cp -a "$src_file" "$dst"
  echo "[add]  $rel"
  [[ "$rel" == "AGENTS.md" ]] && AGENTS_CREATED=1
done < <(find "$TPL_DIR" -mindepth 1 \( -type f -o -type l \) -print0)

# 自动探测技术栈并裁剪 AGENTS.md 的 Commands 与 Architecture & Invariants 区块
if [[ "$AGENTS_CREATED" -eq 1 && -f "$TARGET_ROOT/AGENTS.md" ]]; then
  cmds=""
  invs=""
  if [[ -f "$TARGET_ROOT/go.mod" ]]; then
    cmds+="- Go unit + race: \`go test -race -count=1 -run <TestRegex> ./<pkg>\`\n- Go lint: \`golangci-lint run ./<pkg>/...\`\n"
    invs+="- Go: every spawned goroutine must have an explicit exit path (\`context.Context\` or channel close), race-free state access, and no blocking IO while holding locks.\n"
  fi
  if [[ -f "$TARGET_ROOT/CMakeLists.txt" || -d "$TARGET_ROOT/build-asan" ]]; then
    cmds+="- C++ incremental build (ASan preset): \`cmake --build build-asan --target <target> -j\`\n- C++ single test: \`./build-asan/tests/<bin> --gtest_filter='<Suite.Case>'\`\n"
    invs+="- C/C++: prefer RAII; explicitly trace refcounts/free paths for raw handles (e.g. \`AVFrame\`/\`AVPacket\`, C callbacks, CGO boundaries) and avoid per-packet heap allocations on hot paths.\n"
  elif [[ -f "$TARGET_ROOT/out/Default/build.ninja" || -f "$TARGET_ROOT/BUILD.gn" ]]; then
    cmds+="- C++ GN incremental build: \`ninja -C out/Default\`\n"
    invs+="- C/C++: prefer RAII; explicitly trace refcounts/free paths for raw handles and avoid per-packet heap allocations on hot paths.\n"
  fi
  if [[ -f "$TARGET_ROOT/Cargo.toml" ]]; then
    cmds+="- Rust clippy & test: \`cargo clippy --all-targets -- -D warnings && cargo test\`\n"
    invs+="- Rust: propagate errors explicitly (no \`.unwrap()\`/\`.expect()\` in production paths without proven invariant) and never block inside async executors.\n"
  fi
  if [[ -f "$TARGET_ROOT/pyproject.toml" || -f "$TARGET_ROOT/requirements.txt" || -f "$TARGET_ROOT/setup.py" ]]; then
    cmds+="- Python lint & format: \`ruff check . && ruff format --check .\`\n- Python typecheck: \`pyright\` (or \`mypy\`)\n- Python targeted test: \`pytest -q <path/to/test_file.py>\`\n"
    invs+="- Python: annotate public APIs; never use bare \`except:\`, silent fallback defaults, or mutable default args; always close resources/sessions (\`with\`/\`async with\`) and propagate \`asyncio.CancelledError\`.\n"
  fi
  if [[ -f "$TARGET_ROOT/package.json" ]]; then
    run_cmd="npm run"
    exec_cmd="npx"
    if [[ -f "$TARGET_ROOT/pnpm-lock.yaml" ]]; then
      run_cmd="pnpm"
      exec_cmd="pnpm exec"
    elif [[ -f "$TARGET_ROOT/bun.lock" || -f "$TARGET_ROOT/bun.lockb" ]]; then
      run_cmd="bun run"
      exec_cmd="bunx"
    elif [[ -f "$TARGET_ROOT/yarn.lock" ]]; then
      run_cmd="yarn"
      exec_cmd="yarn"
    fi
    [[ -f "$TARGET_ROOT/tsconfig.json" ]] && cmds+="- Frontend typecheck: \`${exec_cmd} tsc --noEmit\`\n"
    cmds+="- Frontend lint & test: \`${run_cmd} lint\` / \`${run_cmd} test\` (prefer single-file vitest/jest)\n"
    invs+="- Frontend (TS/JS): preserve strict types (no \`as any\` / \`@ts-ignore\` without inline justification); clean up effects/listeners/timers and guard async races (\`AbortController\`/stale checks); derive state instead of syncing via effects.\n"
  fi

  if [[ -n "$cmds" ]]; then
    cmds+="- Changed-scope verification: \`./scripts/verify-changed.sh\`"
    invs+="- Exported symbol, API/schema, or C-ABI change: find all callers via LSP/AST first and migrate callers + assertions in the same edit.\n- Never swallow errors silently or weaken tests to pass; keep edits strictly scoped to the task."
    python3 - "$TARGET_ROOT/AGENTS.md" "$cmds" "$invs" <<'PY'
import re, sys
path = sys.argv[1]
cmds = sys.argv[2].encode("utf-8").decode("unicode_escape")
invs = sys.argv[3].encode("utf-8").decode("unicode_escape")
with open(path, "r", encoding="utf-8") as f:
    text = f.read()
text = re.sub(
    r"(## Commands \(run narrowest scope first\)\n).*?(\n## Architecture & Invariants)",
    lambda m: m.group(1) + cmds + "\n" + m.group(2),
    text,
    flags=re.S,
)
text = re.sub(
    r"(## Architecture & Invariants\n).*?(\n## Verification Gate)",
    lambda m: m.group(1) + invs + "\n" + m.group(2),
    text,
    flags=re.S,
)
with open(path, "w", encoding="utf-8") as f:
    f.write(text)
PY
    echo "[tailor] AGENTS.md commands & invariants matched to detected stack"
  fi
fi

chmod +x "$TARGET_ROOT/scripts/init-hooks.sh"
(cd "$TARGET_ROOT" && ./scripts/init-hooks.sh)
