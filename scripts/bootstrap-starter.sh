#!/usr/bin/env bash
set -euo pipefail

# 一键将 10x/templates/solo-starter 按语言裁剪接入任意项目，或初始化个人全局优质 Skills（支持 curl | bash）
# 用法:
#   项目级接入（默认自动探测技术栈，裁剪 AGENTS.md / 检查脚本 / Skills）:
#     curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash
#   显式指定语言（单语言或多语言组合，支持 go/cpp/rust/python/frontend/android/all）:
#     curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --lang=go,cpp
#   个人全局初始化（新机器一次，装 5 个常驻核心研发 Skills + 按需 /init-solo-starter、/planning-with-files）:
#     curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --install-skill [--lang=frontend|--with-frontend] [--no-community] [--force]

FORCE=0
UPGRADE=0
INSTALL_SKILL=0
WITH_FRONTEND=0
NO_COMMUNITY=0
LANG_ARGS=""
ALL_LANGS="go,cpp,rust,python,frontend,android"

usage() {
  cat <<'EOF'
Usage: bootstrap-starter.sh [OPTIONS]
  (default)          Install solo-starter rules, 5 lightweight skills, and local gates into current repo.
                     Auto-detects repo languages and trims AGENTS.md, scripts, and skills accordingly.
  --lang <list>      Explicitly select languages (comma-separated or repeated):
                     go, cpp, rust, python, frontend, android, all
                     Aliases: golang, c/c++/cc/cxx, rs, py, ts/typescript/fe/web/react/vue/js, kotlin/kt
  --upgrade          Upgrade managed gates, scripts, verifier, and skills in-place while keeping
                     project-owned files (AGENTS.md, CLAUDE.md, REVIEW.md, .cursor/rules/*) untouched
  --force            Overwrite all starter files/skills (preserves AGENTS.md @project-custom block)
  --install-skill    Install global skills into ~/.agents/skills (alias: --setup-global)
  --with-frontend    With --install-skill: also install ui-ux-pro-max globally
  --no-community     With --install-skill: only install local /init-solo-starter (skip GitHub downloads)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force) FORCE=1 ;;
    --upgrade) UPGRADE=1 ;;
    --install-skill|--setup-global) INSTALL_SKILL=1 ;;
    --with-frontend) WITH_FRONTEND=1 ;;
    --no-community) NO_COMMUNITY=1 ;;
    --lang=*)
      val="${1#--lang=}"
      if [[ -z "$val" ]]; then
        echo "[error] --lang requires a value (e.g. --lang=go,cpp)" >&2
        exit 2
      fi
      LANG_ARGS="${LANG_ARGS:+${LANG_ARGS},}${val}"
      ;;
    --lang)
      if [[ $# -lt 2 || -z "${2:-}" || "${2:-}" == -* ]]; then
        echo "[error] --lang requires a value (e.g. --lang go,cpp)" >&2
        exit 2
      fi
      shift
      LANG_ARGS="${LANG_ARGS:+${LANG_ARGS},}${1}"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[error] Unknown option: $1 (use --help for usage)" >&2
      exit 2
      ;;
  esac
  shift
done

normalize_langs() {
  local raw="$1"
  local has_go=0 has_cpp=0 has_rust=0 has_python=0 has_frontend=0 has_android=0
  local items=()
  local item norm
  IFS=',' read -r -a items <<< "$raw"
  for item in "${items[@]}"; do
    norm="$(printf '%s' "$item" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
    [[ -n "$norm" ]] || continue
    case "$norm" in
      all)
        has_go=1; has_cpp=1; has_rust=1; has_python=1; has_frontend=1; has_android=1
        ;;
      go|golang)
        has_go=1
        ;;
      cpp|c++|c|cc|cxx)
        has_cpp=1
        ;;
      rust|rs)
        has_rust=1
        ;;
      python|py)
        has_python=1
        ;;
      frontend|fe|ts|typescript|js|javascript|web|react|vue|svelte|node)
        has_frontend=1
        ;;
      android|kotlin|kt)
        has_android=1
        ;;
      *)
        echo "[error] Unsupported language in --lang: '$item'" >&2
        echo "Supported: go, cpp, rust, python, frontend, android, all" >&2
        exit 2
        ;;
    esac
  done

  local out=""
  [[ "$has_go" -eq 1 ]] && out="${out:+${out},}go"
  [[ "$has_cpp" -eq 1 ]] && out="${out:+${out},}cpp"
  [[ "$has_rust" -eq 1 ]] && out="${out:+${out},}rust"
  [[ "$has_python" -eq 1 ]] && out="${out:+${out},}python"
  [[ "$has_frontend" -eq 1 ]] && out="${out:+${out},}frontend"
  [[ "$has_android" -eq 1 ]] && out="${out:+${out},}android"
  if [[ -z "$out" ]]; then
    echo "[error] --lang specified no valid languages" >&2
    echo "Supported: go, cpp, rust, python, frontend, android, all" >&2
    exit 2
  fi
  printf '%s\n' "$out"
}

SELECTED_LANGS=""
LANG_SOURCE="auto"
if [[ -n "$LANG_ARGS" ]]; then
  SELECTED_LANGS="$(normalize_langs "$LANG_ARGS")"
  LANG_SOURCE="flag"
  if [[ ",$SELECTED_LANGS," == *",frontend,"* ]]; then
    WITH_FRONTEND=1
  fi
fi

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
    if [[ -d "$script_dir/../templates/solo-starter" ]] && { [[ "$INSTALL_SKILL" -ne 1 ]] || [[ -d "$script_dir/../templates/skills/init-solo-starter" ]]; }; then
      echo "$(cd "$script_dir/.." && pwd)"
      return
    fi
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
    if [[ -d "$dst_dir" && "$FORCE" -ne 1 && "$UPGRADE" -ne 1 ]]; then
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
      echo "[add]  $dst_name -> $dst_dir (always-on)"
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
  mkdir -p "$SKILL_BASE/init-solo-starter/assets/scripts" "$SKILL_BASE/init-solo-starter/assets/templates"
  cp -a "$SRC_ROOT/scripts/bootstrap-starter.sh" "$SKILL_BASE/init-solo-starter/assets/scripts/bootstrap-starter.sh"
  chmod +x "$SKILL_BASE/init-solo-starter/assets/scripts/bootstrap-starter.sh"
  cp -a "$SRC_ROOT/templates/solo-starter" "$SKILL_BASE/init-solo-starter/assets/templates/solo-starter"
  echo "[add]  init-solo-starter -> $SKILL_BASE/init-solo-starter (on-demand: /init-solo-starter, self-contained)"

  if [[ "$NO_COMMUNITY" -ne 1 ]]; then
    install_github_skills "multica-ai/andrej-karpathy-skills" "main" "$SKILL_BASE" \
      "skills/karpathy-guidelines:karpathy-guidelines:0"
    install_github_skills "mattpocock/skills" "main" "$SKILL_BASE" \
      "skills/engineering/diagnosing-bugs:diagnosing-bugs:0" \
      "skills/engineering/code-review:code-review:0" \
      "skills/engineering/tdd:tdd:0" \
      "skills/engineering/codebase-design:codebase-design:0"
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
  echo "Global skills ready in $SKILL_BASE."
  echo "Always-on core dev skills: karpathy-guidelines, diagnosing-bugs, code-review, tdd, codebase-design."
  echo "On-demand (/skill): /init-solo-starter, /planning-with-files (and /ui-ux-pro-max with --with-frontend)."
  exit 0
fi
detect_langs() {
  local root="$1"
  python3 - "$root" <<'PY'
import os, sys

root = sys.argv[1]
skip_dirs = {
    ".git", "node_modules", "vendor", ".venv", "venv",
    "target", "dist", "third_party", "testdata", "fixtures",
    "templates", ".agents", ".claude", ".githooks", ".cursor",
    "__pycache__", ".pytest_cache",
}

found = set()

def is_android_gradle(path):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            head = f.read(16384)
    except OSError:
        return False
    markers = (
        "com.android.application",
        "com.android.library",
        "com.android.dynamic-feature",
        "com.android.test",
        "libs.plugins.android",
        "android {",
        "android(",
    )
    return any(m in head for m in markers)

def inspect_dir(dirpath, depth):
    try:
        entries = set(os.listdir(dirpath))
    except OSError:
        return
    if "go.mod" in entries:
        found.add("go")
    if (
        {"CMakeLists.txt", "CMakePresets.json", "BUILD.gn"} & entries
        or os.path.isdir(os.path.join(dirpath, "build-asan"))
        or os.path.isdir(os.path.join(dirpath, "build-tsan"))
        or os.path.isfile(os.path.join(dirpath, "out", "Default", "build.ninja"))
        or os.path.isfile(os.path.join(dirpath, "src", "main", "cpp", "CMakeLists.txt"))
    ):
        found.add("cpp")
    if "Cargo.toml" in entries:
        found.add("rust")
    if {"pyproject.toml", "requirements.txt", "setup.py", "setup.cfg", "Pipfile"} & entries:
        found.add("python")
    if {"package.json", "tsconfig.json"} & entries:
        found.add("frontend")
    if (
        "AndroidManifest.xml" in entries
        or os.path.isfile(os.path.join(dirpath, "src", "main", "AndroidManifest.xml"))
        or any(
            name in entries and is_android_gradle(os.path.join(dirpath, name))
            for name in ("build.gradle", "build.gradle.kts")
        )
    ):
        found.add("android")

    if depth < 1:
        for name in sorted(entries):
            if name in skip_dirs or name.startswith(".") or name.startswith("build"):
                continue
            child = os.path.join(dirpath, name)
            if os.path.isdir(child) and not os.path.islink(child):
                inspect_dir(child, depth + 1)

inspect_dir(root, 0)
order = ["go", "cpp", "rust", "python", "frontend", "android"]
print(",".join(lang for lang in order if lang in found))
PY
}

render_templates() {
  local target_root="$1"
  local langs_csv="$2"
  shift 2
  [[ $# -gt 0 ]] || return 0

  python3 - "$target_root" "$langs_csv" "$@" <<'PY'
import os, re, sys

target_root = os.path.abspath(sys.argv[1])
selected = {x for x in sys.argv[2].split(",") if x}
files = sys.argv[3:]

open_re = re.compile(r"^\s*(?:#|<!--)\s*@lang:([a-zA-Z0-9_,+\s-]+?)\s*(?:-->)?\s*$")
close_re = re.compile(r"^\s*(?:#|<!--)\s*@endlang\s*(?:-->)?\s*$")

def filter_markers(text, path):
    out = []
    stack = []
    for lineno, line in enumerate(text.splitlines(keepends=True), 1):
        m_open = open_re.match(line)
        if m_open:
            tags = {t.strip().lower() for t in m_open.group(1).split(",") if t.strip()}
            stack.append(bool(tags & selected))
            continue
        if close_re.match(line):
            if not stack:
                raise ValueError(f"Unmatched @endlang in {path}:{lineno}")
            stack.pop()
            continue
        if all(stack):
            out.append(line)
    if stack:
        raise ValueError(f"Unclosed @lang block in {path}")
    rendered = "".join(out)
    rendered = re.sub(r"\n{3,}", "\n\n", rendered)
    return rendered.rstrip("\n") + "\n"

def has_tsconfig(root):
    if os.path.isfile(os.path.join(root, "tsconfig.json")):
        return True
    try:
        for name in os.listdir(root):
            if name.startswith(".") or name in {"node_modules", "vendor", "dist", "target"}:
                continue
            if os.path.isfile(os.path.join(root, name, "tsconfig.json")):
                return True
    except OSError:
        pass
    return False

def specialize_agents_md(text, root):
    if "cpp" in selected:
        has_cmake = (
            os.path.isfile(os.path.join(root, "CMakeLists.txt"))
            or os.path.isdir(os.path.join(root, "build-asan"))
        )
        has_gn = (
            os.path.isfile(os.path.join(root, "BUILD.gn"))
            or os.path.isfile(os.path.join(root, "out", "Default", "build.ninja"))
        )
        if has_gn and not has_cmake:
            text = text.replace(
                "- C++ incremental build (ASan preset): `cmake --build build-asan --target <target> -j`\n"
                "- C++ single test: `./build-asan/tests/<bin> --gtest_filter='<Suite.Case>'`\n",
                "- C++ GN incremental build: `ninja -C out/Default`\n",
            )

    if "frontend" in selected:
        run_cmd, test_cmd, exec_cmd = "npm run", "npm test", "npx"
        if os.path.isfile(os.path.join(root, "pnpm-lock.yaml")):
            run_cmd, test_cmd, exec_cmd = "pnpm", "pnpm test", "pnpm exec"
        elif os.path.isfile(os.path.join(root, "bun.lock")) or os.path.isfile(os.path.join(root, "bun.lockb")):
            run_cmd, test_cmd, exec_cmd = "bun run", "bun run test", "bunx"
        elif os.path.isfile(os.path.join(root, "yarn.lock")):
            run_cmd, test_cmd, exec_cmd = "yarn", "yarn test", "yarn"

        if os.path.isfile(os.path.join(root, "package.json")) and not has_tsconfig(root):
            text = text.replace("- Frontend (TS) typecheck: `npx tsc --noEmit`\n", "")
        else:
            text = text.replace("`npx tsc --noEmit`", f"`{exec_cmd} tsc --noEmit`")
        text = text.replace("`npm run lint`", f"`{run_cmd} lint`")
        text = text.replace("`npm test`", f"`{test_cmd}`")

    if "android" in selected:
        if (
            os.path.isfile(os.path.join(root, "app", "build.gradle"))
            or os.path.isfile(os.path.join(root, "app", "build.gradle.kts"))
        ):
            text = text.replace(":<module>:", ":app:")

    return text

agents_path = os.path.abspath(os.path.join(target_root, "AGENTS.md"))
for path in files:
    try:
        with open(path, "r", encoding="utf-8") as f:
            raw = f.read()
    except (OSError, UnicodeDecodeError):
        continue
    updated = raw
    if "@lang:" in updated or "@endlang" in updated:
        updated = filter_markers(updated, path)
    if os.path.abspath(path) == agents_path:
        updated = specialize_agents_md(updated, target_root)
    if updated != raw:
        with open(path, "w", encoding="utf-8") as f:
            f.write(updated)
PY
}

is_project_owned_file() {
  case "$1" in
    AGENTS.md|CLAUDE.md|REVIEW.md|.cursor/rules/*) return 0 ;;
    *) return 1 ;;
  esac
}

restore_agents_custom_block() {
  local prev_file="$1"
  local cur_file="$2"
  python3 - "$prev_file" "$cur_file" <<'PY'
import re, sys

prev_path, cur_path = sys.argv[1], sys.argv[2]
pattern = re.compile(
    r"<!--\s*@project-custom:start\s*-->.*?<!--\s*@project-custom:end\s*-->",
    flags=re.S,
)
with open(prev_path, "r", encoding="utf-8") as f:
    prev = f.read()
m = pattern.search(prev)
if not m:
    sys.exit(0)
custom_block = m.group(0)
with open(cur_path, "r", encoding="utf-8") as f:
    cur = f.read()
if pattern.search(cur):
    updated = pattern.sub(lambda _: custom_block, cur, count=1)
else:
    updated = (
        cur.rstrip("\n")
        + "\n\n## Project Specifics (preserved across `--force` / `--upgrade`)\n"
        + custom_block
        + "\n"
    )
if updated != cur:
    with open(cur_path, "w", encoding="utf-8") as f:
        f.write(updated)
    print("[keep] AGENTS.md (@project-custom block preserved)")
PY
}

TARGET_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
TPL_DIR="$SRC_ROOT/templates/solo-starter"

if [[ "$LANG_SOURCE" == "flag" ]]; then
  echo "[lang]   Languages: $SELECTED_LANGS (from --lang)"
else
  SELECTED_LANGS="$(detect_langs "$TARGET_ROOT")"
  if [[ -n "$SELECTED_LANGS" ]]; then
    echo "[detect] Languages: $SELECTED_LANGS"
  else
    SELECTED_LANGS="$ALL_LANGS"
    echo "[detect] No language manifest found; installing all languages ($ALL_LANGS). Use --lang=... to narrow."
  fi
fi

PREV_AGENTS_FILE=""
if [[ "$FORCE" -eq 1 && -f "$TARGET_ROOT/AGENTS.md" ]]; then
  ensure_tmp
  PREV_AGENTS_FILE="$TMP_DIR/prev_AGENTS.md"
  cp "$TARGET_ROOT/AGENTS.md" "$PREV_AGENTS_FILE"
fi

COPIED_FILES=()
while IFS= read -r -d '' src_file; do
  rel="${src_file#"$TPL_DIR/"}"
  dst="$TARGET_ROOT/$rel"
  mkdir -p "$(dirname "$dst")"
  if [[ -e "$dst" || -L "$dst" ]]; then
    if [[ "$FORCE" -eq 1 ]]; then
      rm -f "$dst"
      cp -a "$src_file" "$dst"
      echo "[force] $rel"
    elif [[ "$UPGRADE" -eq 1 ]] && ! is_project_owned_file "$rel"; then
      rm -f "$dst"
      cp -a "$src_file" "$dst"
      echo "[upgrade] $rel"
    elif [[ "$UPGRADE" -eq 1 ]]; then
      echo "[keep] $rel (project-owned)"
      continue
    else
      echo "[skip] $rel (already exists)"
      continue
    fi
  else
    cp -a "$src_file" "$dst"
    echo "[add]  $rel"
  fi
  if [[ ! -L "$dst" && -f "$dst" ]]; then
    COPIED_FILES+=("$dst")
  fi
done < <(find "$TPL_DIR" -mindepth 1 \( -type f -o -type l \) -print0)

if [[ "${#COPIED_FILES[@]}" -gt 0 ]]; then
  render_templates "$TARGET_ROOT" "$SELECTED_LANGS" "${COPIED_FILES[@]}"
  echo "[tailor] Trimmed AGENTS.md, scripts, and skills for: $SELECTED_LANGS"
fi

if [[ -n "$PREV_AGENTS_FILE" && -f "$PREV_AGENTS_FILE" && -f "$TARGET_ROOT/AGENTS.md" ]]; then
  restore_agents_custom_block "$PREV_AGENTS_FILE" "$TARGET_ROOT/AGENTS.md"
fi

chmod +x "$TARGET_ROOT/scripts/init-hooks.sh"
(cd "$TARGET_ROOT" && ./scripts/init-hooks.sh)
