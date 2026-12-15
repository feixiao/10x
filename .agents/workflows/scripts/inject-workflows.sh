#!/usr/bin/env bash
set -euo pipefail

# Subagent 工作流框架注入脚本
# 用法：curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/.agents/workflows/scripts/inject-workflows.sh | bash

# 检测项目根目录
ROOT_DIR="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

# 创建目录
mkdir -p "$ROOT_DIR/.agents/workflows/templates"
mkdir -p "$ROOT_DIR/.agents/workflows/agents"
mkdir -p "$ROOT_DIR/.agents/workflows/scripts"

# 复制模板
cp "$(dirname "$0")/../templates/parallel-fix.md" "$ROOT_DIR/.agents/workflows/templates/"
cp "$(dirname "$0")/../templates/code-review.md" "$ROOT_DIR/.agents/workflows/templates/"
cp "$(dirname "$0")/../templates/feature-dev.md" "$ROOT_DIR/.agents/workflows/templates/"
cp "$(dirname "$0")/../templates/debug.md" "$ROOT_DIR/.agents/workflows/templates/"

# 复制 Agent 定义
cp "$(dirname "$0")/../agents/coder.md" "$ROOT_DIR/.agents/workflows/agents/"
cp "$(dirname "$0")/../agents/reviewer.md" "$ROOT_DIR/.agents/workflows/agents/"
cp "$(dirname "$0")/../agents/tester.md" "$ROOT_DIR/.agents/workflows/agents/"
cp "$(dirname "$0")/../agents/debugger.md" "$ROOT_DIR/.agents/workflows/agents/"

echo "✅ Subagent 工作流框架已注入到 $ROOT_DIR/.agents/workflows/"