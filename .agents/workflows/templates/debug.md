# 调试工作流

## 适用场景
疑难 bug 排查，需要多维度定位根因。

## 核心原则
- **细粒度任务拆解**：每个调试步骤独立
- **最小必要上下文**：每个 subagent 只读相关日志和代码

## 步骤

### 1. 日志分析（主 Agent 执行）

输入：
- 错误日志
- 错误堆栈

输出：
- 错误发生位置
- 错误发生时间
- 错误上下文

**示例**：
```python
error_log = """
Traceback (most recent call last):
  File "src/auth/jwt.py", line 42, in validate_token
    raise InvalidTokenError("Token expired")
"""
```

### 2. 调用链分析（主 Agent 执行）

从错误位置出发：
- 找到调用方
- 找到被调用方
- 理清调用链

**示例**：
```python
call_chain = [
    "src/api/login.py:login()",
    "src/auth/jwt.py:validate_token()",
    "src/auth/jwt.py:decode_token()"  # 错误发生在这里
]
```

### 3. 复现（主 Agent 执行）

构造最小复现用例：
- 写测试用例
- 跑测试

**示例**：
```python
reproduce_script = """
import jwt
token = jwt.encode({"user": "test"}, "secret", algorithm="HS256")
result = decode_token(token)
"""
```

### 4. 根因定位（主 Agent 执行）

分析代码，找到根因：
- 错误原因
- 修复建议

**示例**：
```python
root_cause = "token 过期后没有刷新机制"
fix_suggestion = "添加 token 刷新机制，触发 401 时自动刷新"
```

### 5. 并行派生（可选）

如果多个问题可以并行排查：

```python
task(
    context="调试以下问题",
    tasks=[
        {
            "name": "debug-jwt",
            "agent": "debugger",
            "task": "分析 JWT 鉴权错误，日志：{log}，代码路径：{file}，输出根因和修复建议",
            "solutionSpace": "只读任务，无修改"
        }
    ]
)
```

## 验收标准

- 根因必须明确
- 修复建议必须可操作
- 人工审查确认

## 熔断机制

- 每个 subagent 最多重试 3 次
- 3 次失败后熔断，人工介入