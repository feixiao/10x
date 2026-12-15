# 需求拆解工作流

## 适用场景
新功能开发，需要分阶段推进（设计→契约→测试→实现）。

## 核心原则
- **细粒度任务拆解**：每个阶段独立
- **最小必要上下文**：每个 subagent 只读自己阶段的文件

## 步骤

### 1. 架构设计（主 Agent 执行）

输入：
- 一句话需求（如"用户可以通过 OAuth 登录"）
- 代码仓库结构

输出：
- 架构设计文档
- 涉及文件列表
- 接口契约

**示例**：
```python
requirement = "用户可以通过 OAuth 登录"
files = ["src/auth/oauth.py", "src/api/login.py"]
contract = "POST /auth/login { provider, token } -> { user_id }"
```

### 2. 接口契约（主 Agent 执行）

对每个接口：
- 定义请求/响应格式
- 定义错误处理
- 定义验收命令

**示例**：
```python
contract = {
    "endpoint": "POST /auth/login",
    "request": {"provider": "github", "token": "xxx"},
    "response": {"user_id": "123"},
    "error": {"401": "Invalid token"},
    "test": "pytest tests/test_auth.py::test_oauth_login"
}
```

### 3. 测试用例（主 Agent 执行）

对每个接口：
- 写测试用例
- 写验收命令

**示例**：
```python
test_cases = [
    {"name": "test_oauth_login", "file": "tests/test_auth.py", "cmd": "pytest tests/test_auth.py::test_oauth_login"}
]
```

### 4. 实现代码（主 Agent 执行）

对每个文件：
- 写实现代码
- 跑测试

**示例**：
```python
files_to_implement = ["src/auth/oauth.py", "src/api/login.py"]
test_cmd = "pytest tests/test_auth.py"
```

### 5. 并行派生（可选）

如果多个接口可以并行实现：

```python
task(
    context="实现以下 API 接口",
    tasks=[
        {
            "name": "implement-oauth",
            "agent": "coder",
            "task": "实现 OAuth 登录接口，涉及文件：src/auth/oauth.py，验收命令：pytest tests/test_auth.py::test_oauth_login",
            "solutionSpace": "只读任务，无修改"
        }
    ]
)
```

## 验收标准

- 所有测试必须通过
- 人工审查 diff，确认无冲突
- 无 Linter 报错

## 熔断机制

- 每个 subagent 最多重试 3 次
- 3 次失败后熔断，人工介入