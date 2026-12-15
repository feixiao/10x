# 代码审查工作流

## 适用场景
PR 审查，需要多维度检查（安全、性能、测试、规范）。

## 核心原则
- **细粒度任务拆解**：每个审查维度独立
- **最小必要上下文**：每个 subagent 只读 diff，不读整个仓库

## 步骤

### 1. 任务拆解（主 Agent 执行）

从 PR 中提取：
- diff 内容（`git diff main...HEAD`）
- PR 描述
- 涉及文件列表

**示例**：
```python
pr_content = {
    "diff": "git diff main...HEAD",
    "description": "添加 JWT 鉴权中间件",
    "files": ["src/auth/jwt.py", "src/auth/middleware.py"]
}
```

### 2. 上下文准备（主 Agent 执行）

对每个审查维度，只传递：
- diff 内容
- 审查规则（如"检查 SQL 注入"）
- 涉及文件路径

**禁止传递**：
- 整个仓库
- 历史对话
- 其他 PR 的信息

### 3. 并行派生

为每个审查维度派生一个 subagent：

```python
task(
    context="审查以下 PR diff",
    tasks=[
        {
            "name": "security-review",
            "agent": "reviewer",
            "task": "检查 diff 中的安全漏洞（SQL 注入、CSRF、XSS、权限问题），输出安全审查报告",
            "solutionSpace": "只读任务，无修改"
        },
        {
            "name": "performance-review",
            "agent": "reviewer",
            "task": "检查 diff 中的性能问题（N+1 查询、内存泄漏、循环优化），输出性能审查报告",
            "solutionSpace": "只读任务，无修改"
        },
        {
            "name": "test-coverage-review",
            "agent": "reviewer",
            "task": "检查 diff 中的测试覆盖（是否覆盖所有分支，是否有边界测试），输出测试覆盖报告",
            "solutionSpace": "只读任务，无修改"
        }
    ]
)
```

### 4. 结果汇总

- 等待所有 subagent 完成
- 汇总审查报告
- 人工审查

## 验收标准

- 每个维度的审查报告必须输出
- 人工审查确认无遗漏
- 所有建议必须可操作

## 熔断机制

- 每个 subagent 最多重试 3 次
- 3 次失败后熔断，人工介入