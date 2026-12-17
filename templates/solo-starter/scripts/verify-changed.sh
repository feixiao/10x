#!/usr/bin/env bash
set -euo pipefail

# 用法:
#   verify-changed.sh           检查工作区所有未提交改动（供任意 Agent/手动调用）
#   verify-changed.sh --staged  仅检查暂存区改动（供 .githooks/pre-commit 调用）

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

STAGED_MODE=0
if [[ "${1:-}" == "--staged" ]]; then
  STAGED_MODE=1
  CHANGED="$(git diff --cached --name-only --diff-filter=ACMR)"
else
  CHANGED="$(git diff --name-only HEAD; git ls-files --others --exclude-standard)"
fi

# 过滤空行、去重、排除构建产物与依赖目录
FILTERED=()
while IFS= read -r f; do
  [[ -n "$f" && -f "$f" ]] || continue
  case "$f" in
    out/*|frontend/dist/*|backend/app/dist/*|*/node_modules/*|node_modules/*|.venv/*|venv/*|dist/*|build/*)
      continue
      ;;
  esac
  FILTERED+=("$f")
done < <(printf '%s\n' "$CHANGED" | sort -u)

[[ "${#FILTERED[@]}" -gt 0 ]] || { echo "No changed files."; exit 0; }

find_nearest_dir() {
  local file="$1"
  local marker="$2"
  local d
  d="$(dirname "$file")"
  while true; do
    if [[ -f "$d/$marker" ]]; then
      printf '%s\n' "$d"
      return 0
    fi
    [[ "$d" == "." || "$d" == "/" ]] && break
    d="$(dirname "$d")"
  done
  return 1
}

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

# @lang:go
# Go：按最近 go.mod（支持根目录与子目录）对受影响包跑 go vet + race 单测 + golangci-lint
GO_FILES=()
while IFS= read -r f; do
  [[ -n "$f" && -f "$f" ]] && GO_FILES+=("$f")
done < <(printf '%s\n' "$CHANGED" | grep -E '\.go$' | sort -u || true)

if [[ "${#GO_FILES[@]}" -gt 0 ]]; then
  GO_MODS=()
  while IFS= read -r m; do
    [[ -n "$m" ]] && GO_MODS+=("$m")
  done < <(
    for f in "${GO_FILES[@]}"; do
      find_nearest_dir "$f" "go.mod" || true
    done | sort -u
  )

  for mod_dir in "${GO_MODS[@]}"; do
    GO_PKGS="$(
      for f in "${GO_FILES[@]}"; do
        m="$(find_nearest_dir "$f" "go.mod" || true)"
        [[ "$m" == "$mod_dir" ]] || continue
        rel="$f"
        [[ "$mod_dir" != "." ]] && rel="${f#"$mod_dir/"}"
        pkg_dir="$(dirname "$rel")"
        if [[ "$pkg_dir" == "." ]]; then
          printf '.\n'
        else
          printf './%s\n' "$pkg_dir"
        fi
      done | sort -u
    )"
    [[ -n "$GO_PKGS" ]] || continue
    (
      cd "$mod_dir"
      echo "==> go vet ($mod_dir)"
      # shellcheck disable=SC2086
      go vet $GO_PKGS
      echo "==> go test -race ($mod_dir)"
      # shellcheck disable=SC2086
      go test -race -count=1 $GO_PKGS
      if command -v golangci-lint >/dev/null 2>&1; then
        echo "==> golangci-lint ($mod_dir)"
        # shellcheck disable=SC2086
        golangci-lint run $GO_PKGS
      fi
    )
  done
fi
# @endlang

# @lang:cpp
# C/C++：增量构建 + 测试（支持 CMake ASan/TSan 与 GN+Ninja）+ 变更源文件 clang-tidy
CPP_FILES=()
CPP_SRCS=()
while IFS= read -r f; do
  if [[ -n "$f" && -f "$f" ]]; then
    CPP_FILES+=("$f")
    case "$f" in
      *.c|*.cc|*.cpp|*.cxx) CPP_SRCS+=("$f") ;;
    esac
  fi
done < <(printf '%s\n' "$CHANGED" | grep -E '\.(c|cc|cpp|cxx|h|hpp)$' | sort -u || true)

if [[ "${#CPP_FILES[@]}" -gt 0 ]]; then
  for san_dir in build-asan build-tsan; do
    if [[ -d "$san_dir" ]]; then
      echo "==> cmake incremental build + ctest ($san_dir)"
      cmake --build "$san_dir" -j
      ctest --test-dir "$san_dir" --output-on-failure
    fi
  done
  for gn_dir in out/asan out/tsan out/Default; do
    if [[ -f "$gn_dir/build.ninja" ]] && command -v ninja >/dev/null 2>&1; then
      echo "==> ninja incremental build ($gn_dir)"
      ninja -C "$gn_dir"
    fi
  done
  if [[ "${#CPP_SRCS[@]}" -gt 0 ]] && command -v clang-tidy >/dev/null 2>&1; then
    for cc_dir in build-asan build out out/Default; do
      if [[ -f "$cc_dir/compile_commands.json" ]]; then
        echo "==> clang-tidy ($cc_dir) on changed sources"
        clang-tidy -p "$cc_dir" --quiet "${CPP_SRCS[@]}"
        break
      fi
    done
  fi
fi
# @endlang

# @lang:rust
# Rust：按受影响 crate 定向 clippy + cargo test（支持 workspace 与子目录）
RS_FILES=()
while IFS= read -r f; do
  [[ -n "$f" && -f "$f" ]] && RS_FILES+=("$f")
done < <(printf '%s\n' "$CHANGED" | grep -E '\.rs$' | sort -u || true)

if [[ "${#RS_FILES[@]}" -gt 0 ]]; then
  RS_CRATES=()
  while IFS= read -r c; do
    [[ -n "$c" ]] && RS_CRATES+=("$c")
  done < <(
    for f in "${RS_FILES[@]}"; do
      find_nearest_dir "$f" "Cargo.toml" || true
    done | sort -u
  )

  for crate_dir in "${RS_CRATES[@]}"; do
    pkg_name="$(awk '
      /^\[package\]/ { in_pkg=1; next }
      /^\[/ { in_pkg=0 }
      in_pkg && /^name[[:space:]]*=/ {
        sub(/^[^"]*"/, ""); sub(/".*$/, ""); print; exit
      }
    ' "$crate_dir/Cargo.toml" || true)"
    (
      cd "$crate_dir"
      if cargo clippy --version >/dev/null 2>&1; then
        if [[ -n "$pkg_name" ]]; then
          echo "==> cargo clippy -p $pkg_name"
          cargo clippy -p "$pkg_name" --all-targets -- -D warnings
        else
          echo "==> cargo clippy ($crate_dir)"
          cargo clippy --all-targets -- -D warnings
        fi
      fi
      if [[ -n "$pkg_name" ]]; then
        echo "==> cargo test -p $pkg_name"
        cargo test -p "$pkg_name"
      else
        echo "==> cargo test ($crate_dir)"
        cargo test
      fi
    )
  done
fi
# @endlang

# @lang:python
# Python：虚拟环境感知 ruff + 类型检查 (pyright/mypy) + 优先定向 pytest
PY_ARR=()
while IFS= read -r f; do
  [[ -n "$f" && -f "$f" ]] && PY_ARR+=("$f")
done < <(printf '%s\n' "$CHANGED" | grep -E '\.py$' | sort -u || true)

if [[ "${#PY_ARR[@]}" -gt 0 ]]; then
  RUFF="$(find_py_bin ruff || true)"
  PYRIGHT="$(find_py_bin pyright || true)"
  MYPY="$(find_py_bin mypy || true)"
  PYTEST="$(find_py_bin pytest || true)"

  if [[ -n "$RUFF" ]]; then
    echo "==> ruff check on changed files"
    "$RUFF" check "${PY_ARR[@]}"
  fi
  if [[ -n "$PYRIGHT" ]]; then
    echo "==> pyright on changed files"
    "$PYRIGHT" "${PY_ARR[@]}"
  elif [[ -n "$MYPY" ]]; then
    echo "==> mypy on changed files"
    "$MYPY" "${PY_ARR[@]}"
  fi
  if [[ -n "$PYTEST" ]] && [[ -d tests || -f pyproject.toml || -f pytest.ini || -f setup.cfg ]]; then
    PY_TESTS=()
    while IFS= read -r t; do
      [[ -n "$t" ]] && PY_TESTS+=("$t")
    done < <(
      for f in "${PY_ARR[@]}"; do
        base="$(basename "$f")"
        if [[ "$base" == test_*.py || "$base" == *_test.py ]]; then
          printf '%s\n' "$f"
        else
          stem="${base%.py}"
          if [[ -d tests ]]; then
            find tests -type f \( -name "test_${stem}.py" -o -name "${stem}_test.py" \) 2>/dev/null || true
          fi
        fi
      done | sort -u
    )
    if [[ "${#PY_TESTS[@]}" -gt 0 ]]; then
      echo "==> pytest (targeted changed tests)"
      "$PYTEST" -q "${PY_TESTS[@]}"
    else
      echo "==> pytest"
      "$PYTEST" -q
    fi
  fi
fi
# @endlang

# @lang:frontend
# 前端 (TypeScript 为主，支持根目录与子目录 package.json)：类型检查 + lint + 关联单测
FE_ARR=()
while IFS= read -r f; do
  [[ -n "$f" && -f "$f" ]] && FE_ARR+=("$f")
done < <(printf '%s\n' "$CHANGED" | grep -E '\.(ts|tsx|mts|cts|vue|svelte|js|jsx|mjs|cjs|css|scss)$' | sort -u || true)

if [[ "${#FE_ARR[@]}" -gt 0 ]]; then
  FE_PKGS=()
  while IFS= read -r p; do
    [[ -n "$p" ]] && FE_PKGS+=("$p")
  done < <(
    for f in "${FE_ARR[@]}"; do
      find_nearest_dir "$f" "package.json" || true
    done | sort -u
  )

  for pkg_dir in "${FE_PKGS[@]}"; do
    PKG_ALL=()
    PKG_CODE=()
    for f in "${FE_ARR[@]}"; do
      p="$(find_nearest_dir "$f" "package.json" || true)"
      [[ "$p" == "$pkg_dir" ]] || continue
      rel="$f"
      [[ "$pkg_dir" != "." ]] && rel="${f#"$pkg_dir/"}"
      PKG_ALL+=("$rel")
      case "$rel" in
        *.ts|*.tsx|*.mts|*.cts|*.vue|*.svelte|*.js|*.jsx|*.mjs|*.cjs)
          PKG_CODE+=("$rel")
          ;;
      esac
    done
    [[ "${#PKG_ALL[@]}" -gt 0 ]] || continue

    (
      cd "$pkg_dir"
      if [[ -f tsconfig.json ]]; then
        VUE_TSC="$(find_node_bin vue-tsc || true)"
        TSC="$(find_node_bin tsc || true)"
        if [[ -n "$VUE_TSC" ]]; then
          echo "==> vue-tsc --noEmit ($pkg_dir)"
          "$VUE_TSC" --noEmit
        elif [[ -n "$TSC" ]]; then
          echo "==> tsc --noEmit ($pkg_dir)"
          "$TSC" --noEmit
        fi
      fi

      BIOME="$(find_node_bin biome || true)"
      ESLINT="$(find_node_bin eslint || true)"
      if [[ -n "$BIOME" ]] && [[ -f biome.json || -f biome.jsonc || -z "$ESLINT" ]]; then
        echo "==> biome check ($pkg_dir)"
        "$BIOME" check "${PKG_ALL[@]}"
      elif [[ -n "$ESLINT" && "${#PKG_CODE[@]}" -gt 0 ]]; then
        echo "==> eslint ($pkg_dir)"
        "$ESLINT" "${PKG_CODE[@]}"
      fi

      if [[ "${#PKG_CODE[@]}" -gt 0 ]]; then
        VITEST="$(find_node_bin vitest || true)"
        JEST="$(find_node_bin jest || true)"
        if [[ -n "$VITEST" ]]; then
          echo "==> vitest run --related ($pkg_dir)"
          "$VITEST" run --related "${PKG_CODE[@]}" --passWithNoTests
        elif [[ -n "$JEST" ]]; then
          echo "==> jest --findRelatedTests ($pkg_dir)"
          "$JEST" --findRelatedTests "${PKG_CODE[@]}" --passWithNoTests
        fi
      fi
    )
  done
fi
# @endlang

# @lang:android
# Android (Kotlin/Java/XML)：ktlint 快检 + 模块定向单测；--staged 跳过慢速 lintDebug（除非 VERIFY_ANDROID_LINT=1）
AND_ARR=()
AND_KT_ARR=()
while IFS= read -r f; do
  if [[ -n "$f" && -f "$f" ]]; then
    AND_ARR+=("$f")
    case "$f" in
      *.kt|*.kts) AND_KT_ARR+=("$f") ;;
    esac
  fi
done < <(printf '%s\n' "$CHANGED" | grep -E '(\.(kt|kts|java)$|(^|/)AndroidManifest\.xml$|(^|/)res/[^/]+/.*\.xml$)' | sort -u || true)

if [[ "${#AND_ARR[@]}" -gt 0 ]]; then
  if [[ "${#AND_KT_ARR[@]}" -gt 0 ]] && command -v ktlint >/dev/null 2>&1; then
    echo "==> ktlint on changed Kotlin files"
    ktlint "${AND_KT_ARR[@]}"
  fi

  GRADLE_CMD=""
  if [[ -x "./gradlew" ]]; then
    GRADLE_CMD="./gradlew"
  elif command -v gradle >/dev/null 2>&1 && [[ -f build.gradle || -f build.gradle.kts || -f settings.gradle || -f settings.gradle.kts ]]; then
    GRADLE_CMD="gradle"
  fi

  if [[ -n "$GRADLE_CMD" ]]; then
    AND_MODULES=()
    while IFS= read -r mod; do
      [[ -n "$mod" ]] && AND_MODULES+=("$mod")
    done < <(
      for f in "${AND_ARR[@]}"; do
        d="$(dirname "$f")"
        while [[ "$d" != "." && "$d" != "/" ]]; do
          if [[ -f "$d/build.gradle" || -f "$d/build.gradle.kts" ]]; then
            printf ':%s\n' "${d//\//:}"
            break
          fi
          d="$(dirname "$d")"
        done
      done | sort -u
    )

    RUN_LINT=1
    if [[ "$STAGED_MODE" -eq 1 && "${VERIFY_ANDROID_LINT:-0}" != "1" ]]; then
      RUN_LINT=0
    fi

    GRADLE_TASKS=()
    if [[ "${#AND_MODULES[@]}" -gt 0 ]]; then
      for mod in "${AND_MODULES[@]}"; do
        GRADLE_TASKS+=("${mod}:testDebugUnitTest")
        [[ "$RUN_LINT" -eq 1 ]] && GRADLE_TASKS+=("${mod}:lintDebug")
      done
    else
      GRADLE_TASKS+=("testDebugUnitTest")
      [[ "$RUN_LINT" -eq 1 ]] && GRADLE_TASKS+=("lintDebug")
    fi
    echo "==> $GRADLE_CMD ${GRADLE_TASKS[*]}"
    "$GRADLE_CMD" "${GRADLE_TASKS[@]}"
  fi
fi
# @endlang

FILTERED_LIST="$(printf '%s\n' "${FILTERED[@]}")"

# 项目级自定义架构守卫扩展点（三振晋升出来的确定性硬约束落脚点）
run_arch_guard() {
  local guard="$1"
  echo "==> $guard"
  if [[ "$STAGED_MODE" -eq 1 ]]; then
    if [[ -x "$guard" ]]; then
      VERIFY_STAGED_MODE="$STAGED_MODE" VERIFY_CHANGED_FILES="$FILTERED_LIST" "$guard" --staged
    else
      VERIFY_STAGED_MODE="$STAGED_MODE" VERIFY_CHANGED_FILES="$FILTERED_LIST" bash "$guard" --staged
    fi
  else
    if [[ -x "$guard" ]]; then
      VERIFY_STAGED_MODE="$STAGED_MODE" VERIFY_CHANGED_FILES="$FILTERED_LIST" "$guard"
    else
      VERIFY_STAGED_MODE="$STAGED_MODE" VERIFY_CHANGED_FILES="$FILTERED_LIST" bash "$guard"
    fi
  fi
}

# 先执行项目自定义验证脚本（如 verify-changed.local.sh），再执行架构守卫
if [[ -f "./scripts/verify-changed.local.sh" ]]; then
  run_arch_guard "./scripts/verify-changed.local.sh"
fi

if [[ -f "./scripts/arch-guards.sh" ]]; then
  run_arch_guard "./scripts/arch-guards.sh"
fi
if [[ -d "./scripts/arch-guards.d" ]]; then
  while IFS= read -r guard; do
    [[ -n "$guard" ]] || continue
    if [[ -x "$guard" || "$guard" == *.sh ]]; then
      run_arch_guard "$guard"
    fi
  done < <(find ./scripts/arch-guards.d -maxdepth 1 -type f ! -name '.*' ! -name '*.md' | sort)
fi
