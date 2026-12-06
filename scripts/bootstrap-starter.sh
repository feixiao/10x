#!/usr/bin/env bash
set -euo pipefail

# 一键将 10x/templates/solo-starter 接入任意项目（支持 curl | bash 远程执行）
# 用法:
#   curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash
#   bash bootstrap-starter.sh [--force] [--install-skill]

FORCE=0
INSTALL_SKILL=0
for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    --install-skill) INSTALL_SKILL=1 ;;
    -h|--help)
      echo "Usage: bootstrap-starter.sh [--force] [--install-skill]"
      exit 0
      ;;
  esac
done

REPO_TARBALL="https://github.com/feixiao/10x/archive/refs/heads/main.tar.gz"
TMP_DIR=""
cleanup() { [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]] && rm -rf "$TMP_DIR"; }
trap cleanup EXIT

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
  TMP_DIR="$(mktemp -d)"
  echo "==> Downloading 10x templates..." >&2
  curl -fsSL "$REPO_TARBALL" | tar -xz -C "$TMP_DIR"
  echo "$TMP_DIR/10x-main"
}

SRC_ROOT="$(resolve_source)"

if [[ "$INSTALL_SKILL" -eq 1 ]]; then
  SKILL_BASE="$HOME/.agents/skills"
  [[ -d "$HOME/.agent/skills" ]] && SKILL_BASE="$HOME/.agent/skills"
  mkdir -p "$SKILL_BASE"
  rm -rf "$SKILL_BASE/init-solo-starter"
  cp -R "$SRC_ROOT/templates/skills/init-solo-starter" "$SKILL_BASE/init-solo-starter"
  echo "Installed global skill: $SKILL_BASE/init-solo-starter"
  echo "Use /init-solo-starter in any project."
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
