# Subagent 工作流框架

> **定位**：可复用的多 Agent 编排框架，通过细粒度任务拆解与最小必要上下文传递，加速开发。

## 目录结构

```
.agents/workflows/
├── README.md                    # 本文件
├── templates/                   # 工作流模板
│   ├── parallel-fix.md          # 并行修复流水线
│   ├── code-review.md           # 代码审查流水线
│   ├── feature-dev.md           # 需求拆解流水线
│   └── debug.md                 # 调试流水线
├── agents/                     # Agent 角色定义
│   ├── coder.md                 # 编码 Agent
│   ├── reviewer.md              # 审查 Agent
│   ├── tester.md                # 测试 Agent
│   └── debugger.md              # 调试 Agent
└── scripts/
    └── inject-workflows.sh      # 一键注入脚本
```

## 核心原则

### 1. 细粒度任务拆解
- 每个工作流模板都有明确的步骤
- 任务拆解规则清晰
- 上下文传递规则明确

### 2. 最小必要上下文
- 只传递任务直接相关的文件路径
- 不传递整个仓库
- 不传递历史对话
- 不传递其他任务的信息

## 使用方式

### 1. 在目标项目中使用

```bash
# 一键注入
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/.agents/workflows/scripts/inject-workflows.sh | bash
```

### 2. 手动复制

```bash
# 复制到目标项目
cp -r .agents/workflows /path/to/target-project/
```

### 3. 调用工作流

```python
# 在 OMP / Claude Code / Cursor 中调用
task(
    context="修复以下 3 个独立 bug",
    tasks=[
        {"name": "fix-auth", "agent": "coder", "task": "修复 JWT 鉴权 bug"},
        {"name": "fix-api", "agent": "coder", "task": "修复用户列表分页 bug"},
        {"name": "fix-ui", "agent": "coder", "task": "修复按钮样式 bug"}
    ]
)
```

## 工作流模板概览

| 模板 | 适用场景 | 核心机制 |
|:---|:---|:---|
| `parallel-fix.md` | 多个独立 bug 修复 | 并行派生，每个 bug 独立上下文 |
| `code-review.md` | PR 审查 | 多维度并行审查（安全、性能、测试） |
| `feature-dev.md` | 新功能开发 | 分阶段推进（设计→契约→测试→实现） |
| `debug.md` | 疑难 bug 排查 | 专项调试（日志分析→调用链→复现） |

## Agent 角色定义

| Agent | 职责 | 输入 | 输出 |
|:---|:---|:---|:---|
| `coder` | 编写代码实现功能 | 任务描述 + 相关文件路径 | 代码实现 + 测试通过 |
| `reviewer` | 审查代码质量 | diff + 审查规则 | 审查报告 |
| `tester` | 编写测试用例 | 代码描述 | 测试用例 + 测试通过 |
| `debugger` | 定位 bug 根因 | 错误日志 + 代码 | 根因分析 + 修复建议 |

## 设计决策

### 决策 1：细粒度模板
- 每个模板都有明确的步骤
- 任务拆解规则清晰
- 上下文传递规则明确

### 决策 2：最小必要上下文
- 只传递任务直接相关的文件路径
- 不传递整个仓库
- 不传递历史对话

### 决策 3：硬验收
- 测试必须通过
- Linter 必须无报错
- 人工审查 diff

### 决策 4：固定重试
- 失败后重试 3 次
- 3 次失败后熔断，人工介入