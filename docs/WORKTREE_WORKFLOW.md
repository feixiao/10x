# 个人多任务 Worktree 并行与反作弊审查指南

> **定位**：面向独立开发者的进阶本地并行方案。当你同时推进多个需求或大改动时，用 `git worktree` 物理隔离工作目录，并用 `audit-diffs.sh` 将业务改动与测试改动切分审查，防止 Agent 串改分支或悄悄削弱测试断言。
>
> 日常单任务开发直接使用根目录 [README.md](../README.md) 的 `solo-starter` 四步流即可，无需引入本方案。

---

## 一、 核心流程

```mermaid
flowchart LR
    Task["1. 定义任务契约<br/>tasks/<id>.md"] --> Start["2. 拉起隔离车间<br/>solo-worktree.sh start"]
    Start --> WT["3. 独立目录编码与跑测<br/>../worktrees/<id>"]
    WT --> Audit["4. 反作弊双切片审查<br/>code.diff vs tests.diff"]
    Audit --> Merge["5. 合入主干并安全清理<br/>merge + close"]
```

- **物理隔离**：每个任务独占独立分支（`feat/<task-id>`）与目录（`../worktrees/<task-id>`），多任务并发互不干扰。
- **工具无关**：创建目录后，直接用你顺手的工具（OMP / Claude Code / Codex / Cursor / VS Code / Aider）在隔离目录内工作即可。
- **防测试作弊**：合入前物理切分纯业务代码改动（`code.diff`）与测试文件改动（`tests.diff`），一眼识破删断言、跳用例等假绿行为。

---

## 二、 端到端实操步骤

> 以下示例以本仓库脚本 `./scripts/solo-worktree.sh` 为准；若通过 `./install.sh <目标项目>` 注入外部项目，将前缀替换为 `./.10x/10x` 即可。

### 1. 创建任务并拉起隔离车间

**方式 A：一句话极速创建（推荐）**
```bash
# 自动嗅探单测框架、生成任务契约卡并创建独立 worktree
./scripts/solo-worktree.sh quick 101-auth "实现 JWT 鉴权中间件" "pytest tests/test_auth.py -v"
```
或使用交互向导：
```bash
./scripts/solo-worktree.sh new
```

**方式 B：手动写契约卡后启动**
```bash
cp tasks/template.md tasks/101-auth.md
# 编辑目标、验收命令与负向清单（严禁触碰范围）
./scripts/solo-worktree.sh start 101-auth "pytest tests/test_auth.py -v"
```

调度器会自动完成：
1. 创建隔离目录 `../worktrees/101-auth` 与分支 `feat/101-auth`；
2. 同步未提交的任务契约卡到该目录；
3. 自动软链 `node_modules` / `.venv` / `venv`，免去重复装依赖。

### 2. 在隔离目录内编码与验证

直接切换到隔离目录，用任意 Coding Agent 或编辑器开工：

```bash
cd ../worktrees/101-auth

# 用编辑器可视化查看与交互
cursor .   # 或 code .

# 或直接启动常用 CLI Agent（按任务卡约束实现并跑通验收命令）
```

> 如需使用 Aider 双模型分流与本地 LiteLLM 网关，可参阅归档文档 [docs/archive/LITELLM_GUIDE.md](./archive/LITELLM_GUIDE.md)。

### 3. 查看并发车间状态与反作弊审查

```bash
# 查看所有活跃车间、分支与未提交状态
./scripts/solo-worktree.sh status

# 切分业务与测试 diff
./scripts/solo-worktree.sh audit 101-auth
```

审计脚本 [`scripts/audit-diffs.sh`](../scripts/audit-diffs.sh) 会在车间生成两份隔离切片：
- `.audit/code.diff`：纯业务实现改动，聚焦逻辑、错误处理与边界条件；
- `.audit/tests.diff`：测试文件改动，重点排查是否放宽断言、注释用例或硬编码绕过。

### 4. 合入主干并安全清理

```bash
git checkout main
git merge feat/101-auth

# 安全注销隔离目录
./scripts/solo-worktree.sh close 101-auth
```

`close` 内置两层防误删校验：
- 检查车间是否存在未提交修改或未跟踪文件；
- 通过 `git branch --merged` 检查分支是否已真正合入主干，未合入时发出警告拦截。

---

## 三、 常用命令速查

| 场景 | 命令 |
| :--- | :--- |
| 一句话新建任务并起车间 | `./scripts/solo-worktree.sh quick <id> "<需求>" "<验收命令>"` |
| 交互式向导建任务 | `./scripts/solo-worktree.sh new` |
| 为已有任务卡起车间 | `./scripts/solo-worktree.sh start <id> "<验收命令>"` |
| 查看所有活跃车间 | `./scripts/solo-worktree.sh status` |
| 执行业务/测试双切片审计 | `./scripts/solo-worktree.sh audit <id>` |
| 独立对任意分支范围做审计 | `bash scripts/audit-diffs.sh <base>...HEAD .audit` |
| 安全清理已完成车间 | `./scripts/solo-worktree.sh close <id>` |
