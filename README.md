# 10x：独立开发者 AI-Native 研发工作流

本项目聚焦**独立开发者（Solo Developer）**如何用**工具无关的规则、轻量 Skills 与本地确定性门禁**，在日常编码（OMP / Claude Code / Cursor / Codex / Aider）中把 AI 输出收窄到高确定性闭环。

> 🏢 团队与企业级安全合规方案（OpenHands 沙盒、PostgreSQL 全量审计、CI 门禁）见独立文档：[ENTERPRISE_README.md](./ENTERPRISE_README.md)。

---

## 🎯 核心方案：如何提效与保证质量

AI 写局部语法和 happy path 很快，但容易**返工**（每次重复口述规范、改错调用链、跨工具规则失效）和**假绿**（测试自证、吞错、类型逃逸、顺手乱改无关代码）。本仓库不靠写更长的 Prompt，而是采用**四层工具无关方案**把经验外置为确定性约束：

| 维度 | 核心痛点 | 我们用的方案 | 对应落地点 |
| :--- | :--- | :--- | :--- |
| **提效：一次配置，全工具复用** | 每开新会话重复讲规范；在 OMP / Claude Code / Cursor / Aider 间切换规则不同步 | **单一规则源 + 薄适配层 + 自动探测裁剪**：自动识别项目技术栈，生成精简规则，所有工具共用同一套约束 | `AGENTS.md` + `CLAUDE.md` / `.cursor/rules/` / `.aider.conf.yml` + [`bootstrap-starter.sh`](./scripts/bootstrap-starter.sh) |
| **提效：低上下文负担 + 秒级反馈** | 全量规则塞进上下文稀释注意力；每次改动跑全量测试太慢 | **按需 Skills + 增量检查**：高风险流程仅触发时加载；只对改动文件/受影响包跑快检与关联测试 | `.agents/skills/` + [`post-edit-check.sh`](./templates/solo-starter/scripts/post-edit-check.sh) + [`verify-changed.sh`](./templates/solo-starter/scripts/verify-changed.sh) |
| **保质量：改前收窄边界** | 陌生模块靠猜直接改；大改动写完 500 行才发现架构不对 | **先查再定契约**：陌生路径强制只读追踪调用链与生命周期；跨文件改动先确认契约、不变量与非目标再动笔 | `/trace` + `/spec-change` |
| **保质量：机器门禁 + 反作弊审 Diff** | AI 静默吞错、用 `as any`/`# type: ignore` 绕过、或改弱断言骗过测试 | **两层物理拦截 + 独立审 Diff**：编辑后即时静态快检，提交前 `pre-commit` 强跑类型检查/竞态/ASan/单测；合并前专项审假绿与漏改调用方（多任务时可选 Worktree + 业务/测试 diff 物理切分） | `.githooks/pre-commit` + `/verify-diff` +（可选）[`audit-diffs.sh`](./scripts/audit-diffs.sh) |

---

## ⚡ 10 秒接入任意项目

在目标项目根目录执行一行命令（免 clone，自动探测 **Go / C++(CMake/GN) / Rust / Python / 前端(TS/JS)** 并裁剪 `AGENTS.md` 命令与不变量，已存在文件默认跳过不覆盖）：

```bash
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash
```
- **强制覆盖已有模板文件**：末尾加 `-s -- --force`
- **新机器一键安装全局 `/init-solo-starter` Skill**（之后在任意项目内输入 `/init-solo-starter` 即可由 Agent 按项目定制）：
  ```bash
  curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --install-skill
  ```

注入后目标项目获得：
- **唯一规则源**：`AGENTS.md`（附带 `CLAUDE.md`、`.cursor/rules/00-agents.mdc`、`.aider.conf.yml` 薄适配层）
- **三个按需 Skills**：`.agents/skills/`（`trace` / `spec-change` / `verify-diff`，并软链到 `.claude/skills`）
- **两层本地门禁**：`scripts/post-edit-check.sh`、`scripts/verify-changed.sh` 与 `.githooks/pre-commit`（通过 `git config core.hooksPath .githooks` 自动生效）

---

## 🔁 独立开发者日常 4 步工作流

```mermaid
flowchart LR
    Explore["1. 陌生路径<br/>/trace"] --> Spec["2. 复杂改动<br/>/spec-change"]
    Spec --> Code["3. 编码与即时快检<br/>post-edit-check.sh"]
    Code --> Gate["4. 审 Diff 与提交门禁<br/>/verify-diff + verify-changed.sh"]
```

| 阶段 | 触发方式 | 做什么 | 对应资产 |
| :--- | :--- | :--- | :--- |
| **1. 摸清调用链** | `/trace` | 只读追踪调用链、锁/并发归属与资源生命周期，不乱猜直接改 | [`trace/SKILL.md`](./templates/solo-starter/.agents/skills/trace/SKILL.md) |
| **2. 先定契约** | `/spec-change` | 跨文件、状态机或协议改动前，先确认接口契约、不变量与非目标 | [`spec-change/SKILL.md`](./templates/solo-starter/.agents/skills/spec-change/SKILL.md) |
| **3. 编码快检** | 编辑后自动触发（Hook / 手动） | 单文件格式化 + 静态快检（`gofmt`/`go vet`、`clang-format`/`clang-tidy`、`rustfmt`、`ruff`、`biome`/`prettier`/`eslint`） | [`post-edit-check.sh`](./templates/solo-starter/scripts/post-edit-check.sh) |
| **4. 验收提交** | `/verify-diff` + `git commit` | 反作弊审 Diff（查自证测试/吞错/类型逃逸/越界）+ 增量验证（`go test -race`、CMake ASan/TSan、GN/Ninja、`cargo clippy/test`、`ruff`/`pyright`/`pytest`、`tsc --noEmit`/`biome`/`eslint`/`vitest`/`jest`） | [`verify-diff/SKILL.md`](./templates/solo-starter/.agents/skills/verify-diff/SKILL.md)<br>[`verify-changed.sh`](./templates/solo-starter/scripts/verify-changed.sh)<br>[`pre-commit`](./templates/solo-starter/.githooks/pre-commit) |

---

## 📖 方法论与语言专项规范

- **[AI 辅助编码工作流与代码质量验收指南](./docs/AI_CODING_WORKFLOW_AND_QA.md)**：AI 代码典型失效模式、输入硬约束、四层质量漏斗、10 分钟 Review 清单，以及 **Go + Modern C/C++（FFmpeg/WebRTC/GStreamer/NDK）+ CGO/SWIG + Python + 前端（TS/React/Vue）** 专项规则与门禁配置。

---

## 🧩 可选进阶组件（按需启用，非日常必需）

以下组件仅在特定场景下按需使用，不影响上述核心工作流：

| 组件 | 适用场景 | 入口与文档 |
| :--- | :--- | :--- |
| **多任务 Worktree 并行** | 同时推进多个隔离分支，并切分 `code.diff` / `tests.diff` 防测试作弊 | [`scripts/solo-worktree.sh`](./scripts/solo-worktree.sh) · [`scripts/audit-diffs.sh`](./scripts/audit-diffs.sh) · [Worktree 并行指南](./docs/WORKTREE_WORKFLOW.md) |
| **Supervisor 状态机 + MCP 矩阵** | 需要无人值守多阶段编排、连续失败 3 次熔断、只读巡检/运维 MCP | [`scripts/supervisor.py`](./scripts/supervisor.py) · [`mcp_servers/`](./mcp_servers/) · [Supervisor 指南（归档）](./docs/archive/SUPERVISOR_GUIDE.md) · [终态蓝图](./ai_native.md) |
| **本地统一模型网关（LiteLLM）** | 仅在使用 Aider 8:2 混合分流或统一多工具模型入口时部署（OMP / Claude Code / Cursor 直连模型无需此项） | [`configs/litellm.yaml`](./configs/litellm.yaml) · [LiteLLM 网关指南（归档）](./docs/archive/LITELLM_GUIDE.md) |

*(注：若需将上述旧 `.10x/` 进阶套件注入外部项目，可使用 `./install.sh /path/to/project [--mode=full]`；运行本仓库自动化测试：`python3 tests/test_ai_native_suite.py`。)*

---

## 目录结构

```text
.
├── README.md                           # 独立开发者核心工作流总览
├── ENTERPRISE_README.md                # 团队与企业级安全合规方案（已拆分）
├── templates/
│   ├── solo-starter/                   # 核心：跨工具规则 (AGENTS.md)、Skills 与本地门禁脚手架
│   └── skills/init-solo-starter/       # 核心：一键初始化任意项目的全局 Skill
├── scripts/
│   ├── bootstrap-starter.sh            # 核心：免 clone 远程一键接入脚本
│   ├── solo-worktree.sh                # 进阶：多任务 Git Worktree 物理隔离调度器
│   ├── audit-diffs.sh                  # 进阶：业务/测试双切片防作弊脚本
│   └── supervisor.py                   # 进阶：多角色状态机调度器 + 熔断保护
├── docs/
│   ├── AI_CODING_WORKFLOW_AND_QA.md    # 核心：AI 编码工作流与代码质量验收指南 (含 Go/C++/CGO)
│   ├── WORKTREE_WORKFLOW.md            # 进阶：个人多任务 Worktree 并行与反作弊审查指南
│   └── archive/                        # 归档：Supervisor 状态机与 LiteLLM 网关指南
├── mcp_servers/                        # 进阶：轻量 Stdio MCP (biz_inspector / infra_devops)
├── configs/                            # 进阶：litellm.yaml / mcp.json / docker-compose.yml
├── tasks/template.md                   # 进阶：任务契约卡模板
├── ai_native.md                        # 进阶：终态目标蓝图
├── install.sh                          # 进阶：旧 .10x/ 套件注入脚本
└── tests/test_ai_native_suite.py       # 自动化验证测试套件
```
