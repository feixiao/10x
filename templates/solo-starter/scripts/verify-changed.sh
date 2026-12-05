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

# 2. C/C++：增量构建并跑测试（支持 CMake ASan/TSan 与 GN+Ninja）
CPP_FILES="$(printf '%s\n' "$CHANGED" | grep -E '\.(c|cc|cpp|cxx|h|hpp)$' || true)"
if [[ -n "$CPP_FILES" ]]; then
  for san_dir in build-asan build-tsan; do
    if [[ -d "$san_dir" ]]; then
      echo "==> cmake incremental build + ctest ($san_dir)"
      cmake --build "$san_dir" -j
      ctest --test-dir "$san_dir" --output-on-failure
    fi
  done
  for gn_dir in out/asan out/tsan out/Default; do
    if [[ -f "$gn_dir/build.ninja" ]] && command -v ninja >/dev/null; then
      echo "==> ninja incremental build ($gn_dir)"
      ninja -C "$gn_dir"
    fi
  done
fi

# 3. Rust：clippy + cargo test
RS_FILES="$(printf '%s\n' "$CHANGED" | grep -E '\.rs$' || true)"
if [[ -n "$RS_FILES" && -f Cargo.toml ]]; then
  if cargo clippy --version >/dev/null 2>&1; then
    echo "==> cargo clippy"
    cargo clippy --all-targets -- -D warnings
  fi
  echo "==> cargo test"
  cargo test
fi

# 4. Python：ruff + pytest
PY_FILES="$(printf '%s\n' "$CHANGED" | grep -E '\.py$' || true)"
if [[ -n "$PY_FILES" ]]; then
  if command -v ruff >/dev/null; then
    echo "==> ruff check on changed files"
    # shellcheck disable=SC2086
    ruff check $PY_FILES
  fi
  if command -v pytest >/dev/null && [[ -d tests || -f pyproject.toml ]]; then
    echo "==> pytest"
    pytest
  fi
fi
