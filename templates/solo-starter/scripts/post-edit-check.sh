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

case "$FILE" in
  *.go)
    if command -v gofmt >/dev/null; then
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
    pkg_dir="$(dirname "$FILE")"
    [[ "$pkg_dir" == /* || "$pkg_dir" == .* ]] || pkg_dir="./$pkg_dir"
    go vet "$pkg_dir"
    ;;
  *.c|*.cc|*.cpp|*.cxx|*.h|*.hpp)
    if command -v clang-format >/dev/null; then
      if [[ "$CHECK_ONLY" -eq 1 ]]; then
        clang-format --dry-run --Werror "$FILE"
      else
        clang-format -i "$FILE"
      fi
    fi
    if [[ -f build-asan/compile_commands.json ]] && command -v clang-tidy >/dev/null; then
      clang-tidy -p build-asan --quiet "$FILE"
    fi
    ;;
esac
