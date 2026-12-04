#!/usr/bin/env bash
set -euo pipefail

# 用法:
#   verify-changed.sh           检查工作区所有未提交改动（供任意 Agent/手动调用）
#   verify-changed.sh --staged  仅检查暂存区改动（供 .githooks/pre-commit 调用）

if [[ "${1:-}" == "--staged" ]]; then
  CHANGED="$(git diff --cached --name-only --diff-filter=ACMR)"
else
  CHANGED="$(git diff --name-only HEAD; git ls-files --others --exclude-standard)"
fi
[[ -n "$CHANGED" ]] || { echo "No changed files."; exit 0; }

GO_PKGS="$(printf '%s\n' "$CHANGED" | awk '/\.go$/ {if (index($0, "/") == 0) print "."; else {sub(/\/[^\/]+$/, ""); print "./" $0}}' | sort -u)"
if [[ -n "$GO_PKGS" && -f go.mod ]]; then
  echo "==> go test -race on changed packages"
  # shellcheck disable=SC2086
  go test -race -count=1 $GO_PKGS
  if command -v golangci-lint >/dev/null; then
    echo "==> golangci-lint on changed packages"
    # shellcheck disable=SC2086
    golangci-lint run $GO_PKGS
  fi
fi

# 2. C/C++：增量构建并跑 ctest（按项目把 build-asan 换成实际构建目录）
CPP_FILES="$(printf '%s\n' "$CHANGED" | grep -E '\.(c|cc|cpp|cxx|h|hpp)$' || true)"
if [[ -n "$CPP_FILES" && -d build-asan ]]; then
  echo "==> cmake incremental build + ctest (build-asan)"
  cmake --build build-asan -j
  ctest --test-dir build-asan --output-on-failure
fi
