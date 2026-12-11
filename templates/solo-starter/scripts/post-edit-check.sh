#!/usr/bin/env bash
set -euo pipefail

# 用法:
#   post-edit-check.sh <file>          编辑后自动格式化 + 静态快检（OMP/编辑器/手动）
#   post-edit-check.sh --check <file>  仅检查不改文件（用于 git pre-commit）
#   echo '{"tool_input":{"file_path":"..."}}' | post-edit-check.sh  （Claude Code Hook）

CHECK_ONLY=0
if [[ "${1:-}" == "--check" ]]; then
  CHECK_ONLY=1
  shift
fi

FILE="${1:-}"
if [[ -z "$FILE" ]] && ! [[ -t 0 ]]; then
  FILE="$(jq -r '.tool_input.file_path // empty' 2>/dev/null || true)"
fi
[[ -n "$FILE" && -f "$FILE" ]] || exit 0

# @lang:python
find_py_bin() {
  local bin="$1"
  if [[ -x "./.venv/bin/$bin" ]]; then
    printf '%s\n' "./.venv/bin/$bin"
  elif [[ -x "./venv/bin/$bin" ]]; then
    printf '%s\n' "./venv/bin/$bin"
  elif command -v "$bin" >/dev/null 2>&1; then
    command -v "$bin"
  fi
}
# @endlang

# @lang:frontend
find_node_bin() {
  local bin="$1"
  if [[ -x "./node_modules/.bin/$bin" ]]; then
    printf '%s\n' "./node_modules/.bin/$bin"
  elif command -v "$bin" >/dev/null 2>&1; then
    command -v "$bin"
  fi
}
# @endlang

case "$FILE" in
# @lang:go
  *.go)
    if command -v gofmt >/dev/null 2>&1; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        unformatted="$(gofmt -l "$FILE")"
        if [[ -n "$unformatted" ]]; then
          echo "gofmt required: $unformatted" >&2
          exit 1
        fi
      else
        gofmt -w "$FILE"
      fi
    fi
    ;;
# @endlang
# @lang:cpp
  *.c|*.cc|*.cpp|*.cxx|*.h|*.hpp)
    if command -v clang-format >/dev/null 2>&1; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        clang-format --dry-run --Werror "$FILE"
      else
        clang-format -i "$FILE"
      fi
    fi
    ;;
# @endlang
# @lang:rust
  *.rs)
    if command -v rustfmt >/dev/null 2>&1; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        rustfmt --check "$FILE"
      else
        rustfmt "$FILE"
      fi
    fi
    ;;
# @endlang
# @lang:python
  *.py)
    RUFF="$(find_py_bin ruff || true)"
    if [[ -n "$RUFF" ]]; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        "$RUFF" format --check "$FILE"
      else
        "$RUFF" format "$FILE"
      fi
      "$RUFF" check "$FILE"
    fi
    ;;
# @endlang
# @lang:frontend
  *.ts|*.tsx|*.mts|*.cts|*.vue|*.svelte|*.js|*.jsx|*.mjs|*.cjs|*.css|*.scss)
    BIOME="$(find_node_bin biome || true)"
    PRETTIER="$(find_node_bin prettier || true)"
    ESLINT="$(find_node_bin eslint || true)"
    if [[ -n "$BIOME" ]] && [[ -f biome.json || -f biome.jsonc || ( -z "$ESLINT" && -z "$PRETTIER" ) ]]; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        "$BIOME" check "$FILE"
      else
        "$BIOME" check --write "$FILE"
      fi
    else
      if [[ -n "$PRETTIER" ]]; then
        if [[ "$CHECK_ONLY" -eq 1 ]]; then
          "$PRETTIER" --check "$FILE"
        else
          "$PRETTIER" --write "$FILE"
        fi
      fi
      case "$FILE" in
        *.ts|*.tsx|*.mts|*.cts|*.vue|*.svelte|*.js|*.jsx|*.mjs|*.cjs)
          if [[ -n "$ESLINT" ]]; then
            "$ESLINT" "$FILE"
          fi
          ;;
      esac
    fi
    ;;
# @endlang
# @lang:android
  *.kt|*.kts)
    if command -v ktlint >/dev/null 2>&1; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        ktlint "$FILE"
      else
        ktlint --format "$FILE"
      fi
    elif command -v ktfmt >/dev/null 2>&1; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        ktfmt --dry-run --set-exit-if-changed "$FILE"
      else
        ktfmt "$FILE"
      fi
    fi
    ;;
  *.java)
    if command -v google-java-format >/dev/null 2>&1; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        google-java-format --dry-run --set-exit-if-changed "$FILE"
      else
        google-java-format -i "$FILE"
      fi
    fi
    ;;
# @endlang
esac
