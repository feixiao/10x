# 并行修复工作流

## 适用场景
多个独立 bug，互不依赖。

## 核心原则
- **细粒度任务拆解**：每个 bug 独立拆解
- **最小必要上下文**：每个 subagent 只读自己负责的文件

## 步骤

### 1. 任务拆解（主 Agent 执行）

对每个 bug：
- 通过错误堆栈或 `git diff` 定位涉及文件
- 提取验收命令（如 `pytest tests/test_auth.py`）
- 构造任务描述：`修复 <bug_id>，涉及文件 <file_list>，验收命令 <test_cmd>`

**示例**：
```python
bugs = [
    {"id": "auth-001", "files": ["src/auth/jwt.py"], "test": "pytest tests/test_auth.py"},
    {"id": "api-002", "files": ["src/api/users.py"], "test": "pytest tests/test_users.py"},
    {"id": "ui-003", "files": ["src/ui/button.tsx"], "test": "npm test -- button.test.tsx"}
]
```

### 2. 上下文准备（主 Agent 执行）

对每个 bug，只传递：
- 涉及的文件路径（不传递整个目录）
- 验收命令
- 错误堆栈（如果有）

**禁止传递**：
- 整个仓库
- 历史对话
- 其他 bug 的信息

### 3. 并行派生

为每个 bug 派生一个 subagent：

```python
task(
    context="修复以下独立 bug",
    tasks=[
        {
            "name": f"fix-{bug['id']}",
            "agent": "coder",
            "task": f"修复 {bug['id']}，涉及文件：{bug['files']}，验收命令：{bug['test']}",
            "solutionSpace": "只读任务，无修改"
        }
        for bug in bugs
    ]
)
```

### 4. 结果汇总

- 等待所有 subagent 完成
- 汇总所有 diff
- 人工审查

## 验收标准

- 每个 subagent 的测试必须通过
- 人工审查 diff，确认无冲突
- 无 Linter 报错

## 熔断机制

- 每个 subagent 最多重试 3 次
- 3 次失败后熔断，人工介入