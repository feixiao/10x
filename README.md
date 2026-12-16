# 10x：独立开发者 AI-Native 研发工作流

本项目聚焦**独立开发者（Solo Developer）**如何用**工具无关的规则、轻量 Skills 与本地确定性门禁**，在日常编码（OMP / Claude Code / Cursor / Codex）中把 AI 输出收窄到高确定性闭环。

> 🏢 团队与企业级安全合规方案（OpenHands 沙盒、PostgreSQL 全量审计、CI 门禁）见独立文档：[ENTERPRISE_README.md](./ENTERPRISE_README.md)。

---

## 🎯 怎么提效？怎么保证质量？

核心思路只有一句话：**别每次靠写很长的提示词管 AI，而是用「一份规则 + 五个按需指令 + 本地硬门禁」，把怎么写、怎么验收和踩坑怎么沉淀固定下来。**

### 怎么提效（少重复、少返工）
1. **配一次，所有 AI 工具通用**：一条命令自动识别项目语言，生成一份 `AGENTS.md`（同步适配 OMP / Claude Code / Cursor / Codex），不用每次开新对话重复讲规范。
2. **不拖慢上下文，只检改动部分**：工作流指令（Skills）用到时才加载；检查脚本只针对改过的文件跑格式化、类型检查和相关测试，几秒出结果。

### 怎么保证质量（不乱改、不糊弄）
1. **动笔前先对齐**：不熟的模块先 `/trace` 查清调用链；大改动先 `/spec-change` 确认范围和边界，避免写完几百行才发现方向错了。
2. **机器自动拦错**：改完文件自动跑格式与静态检查；`git commit` 前由 `.githooks/pre-commit` 强跑类型检查、竞态/内存检查和单测，过不了不让提交。
3. **防门禁篡改与反“假绿”**：`.claude/settings.json` 在 `Edit|Write` 侧即时阻断直改受保护门禁/规则/Skill/Workflow，在 `Bash` 侧拦截 `--no-verify` / `git push -f` / `HUSKY=0` 与凭据读取，`.githooks/pre-commit` 兜底阻断未经人工放行（`ALLOW_GATE_EDIT=1`）的篡改提交；`/verify-diff` 要求高风险改动委托独立 `verifier` 核查门禁篡改、否定盲区与 Bugfix 回退验红。
4. **双环进化不膨胀**：返工、线上事故或每周手动跑 `/retro`，把真实踩坑或灰度/生产报错先转成最小复现与 Commit/告警锚点记入 `LESSONS.md`，跨 3 天复发（或高危生产逃逸）再经人工审批晋升进 `scripts/arch-guards.sh` 或 `AGENTS.md`，同时清理过期规则。

---

## ⚡ 10 秒接入任意项目

在目标项目根目录执行一行命令（免 clone，自动探测根目录及一级子目录的 **Go / C++(CMake/GN) / Rust / Python / 前端(TS) / Android(Kotlin/Java)**，**按语言裁剪 `AGENTS.md`、检查脚本与 5 个本地 Skills**，已存在文件默认跳过不覆盖）：

```bash
# 自动探测项目语言并裁剪安装
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash

# 或显式指定语言（支持单语言或逗号组合：go / cpp / rust / python / frontend / android / all）
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --lang=go
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --lang=go,cpp
```
- **无损升级已有项目的门禁、脚本与 Skills（不覆写项目自定义的 `AGENTS.md` / `REVIEW.md`）**：追加 `--upgrade`（例如 `bash -s -- --upgrade`）
- **强制重建全部模板并重新按语言裁剪**：追加 `--force`（例如 `bash -s -- --lang=python --force`，自动保留 `AGENTS.md` 中 `<!-- @project-custom:start -->` 区块内的项目专属内容）
- **本机多项目高频使用**：可软链 `ln -sf /path/to/10x/scripts/bootstrap-starter.sh ~/.local/bin/10x-init`，在任意仓库直接跑 `10x-init` 或 `10x-init --upgrade`
- **新机器一键初始化个人全局 Skills**（安装 5 个常驻核心研发 Skill + 按需 `/init-solo-starter`、`/planning-with-files` 到 `~/.agents/skills`，不污染业务项目）：
  ```bash
  curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --install-skill
  ```
  - 前端开发可追加 `--lang=frontend`（或 `--with-frontend`）一并安装 `/ui-ux-pro-max`；离线/仅装底座加 `--no-community`。

注入后目标项目获得（仅包含当前项目语言规则与门禁，零无关语言噪音）：
- **唯一规则源 + 审查策略**：`AGENTS.md`（附带 `CLAUDE.md`、`.cursor/rules/00-agents.mdc` 薄适配层）与 `REVIEW.md`（限 nit 数量、排除 CI 已覆盖项）
- **五个按需 Skills + 独立验收子代理**：`.agents/skills/`（`trace` / `spec-change` / `slice-exec` / `verify-diff` / `retro`，按语言裁剪，并软链到 `.claude/skills`）与只读独立上下文子代理 `.claude/agents/verifier.md`
- **两层本地门禁 + OS 级沙箱凭据隔离**：`scripts/post-edit-check.sh`、`scripts/verify-changed.sh`（按语言裁剪，自动执行可选的 `scripts/arch-guards.sh` / `scripts/arch-guards.d/*.sh`）、`.claude/settings.json`（OS 沙箱屏蔽 `~/.ssh`/`~/.aws` 及敏感 Token 环境变量）与 `.githooks/pre-commit`（内置防门禁篡改保护，通过 `git config core.hooksPath .githooks` 自动生效）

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
| **2. 先定契约** | `/spec-change` | 跨文件、状态机或协议改动前，先确认接口契约、不变量、非目标、2–3 条失败反例与跨层核心术语 | [`spec-change/SKILL.md`](./templates/solo-starter/.agents/skills/spec-change/SKILL.md) |
| **2b. 切片执行** | `/slice-exec` | 大改动拆成互不重叠文件的原子切片，高端模型出契约、低端模型每片空上下文执行并逐片提交 | [`slice-exec/SKILL.md`](./templates/solo-starter/.agents/skills/slice-exec/SKILL.md) |
| **3. 编码快检** | 编辑后自动触发（Hook / 手动） | 毫秒级单文件格式化与快检（`gofmt`、`clang-format`、`rustfmt`、`ruff`、`biome`/`prettier`/`eslint`、`ktlint`/`ktfmt`/`google-java-format`） | [`post-edit-check.sh`](./templates/solo-starter/scripts/post-edit-check.sh) |
| **4. 验收提交** | `/verify-diff` + `git commit` | 高风险改动交只读 `verifier` 独立复核（反门禁篡改、否定盲区、Bugfix 回退验红）+ 增量验证 + 可选 `scripts/arch-guards.sh` 架构守卫（`Edit\|Write` 钩子与 `pre-commit` 默认阻断未经 `ALLOW_GATE_EDIT=1` 的门禁/规则/Skill/Workflow 篡改；Android 默认跳过慢速 `lintDebug`，可设 `VERIFY_ANDROID_LINT=1` 开启） | [`verify-diff/SKILL.md`](./templates/solo-starter/.agents/skills/verify-diff/SKILL.md)<br>[`verifier.md`](./templates/solo-starter/.claude/agents/verifier.md)<br>[`verify-changed.sh`](./templates/solo-starter/scripts/verify-changed.sh)<br>[`pre-commit`](./templates/solo-starter/.githooks/pre-commit) |
| **5. 慢环复盘（按需）** | `/retro` | 扫描近期返工与灰度/生产报错（先转最小复现）记入 `LESSONS.md`，跨 3 天复发或高危生产逃逸建议经人工审批晋升至 `arch-guards` / `AGENTS.md`，并定期清理过期规则 | [`retro/SKILL.md`](./templates/solo-starter/.agents/skills/retro/SKILL.md) |

---

## 🤝 个人全局精选 Skills（分层触发，不污染项目）

项目内只保留 5 个超轻量、绑定本地门禁的底座 Skill（`/trace`、`/spec-change`、`/slice-exec`、`/verify-diff`、`/retro`）；以下社区优质 Skill 通过 `--install-skill` 统一安装到个人全局 `~/.agents/skills`：**仅保留 5 个高频核心研发 Skill 常驻自动触发**（总描述 ~1.2KB），其余重型/专项 Skill 自动注入 `disable-model-invocation: true`（手动 `/<skill>` 按需调用，不拖慢路由）：

| 场景 | 精选 Skill（上游来源） | 触发方式 | 与项目底座的分工 | 安装方式 |
| :--- | :--- | :--- | :--- | :--- |
| **编码防过度设计** | `karpathy-guidelines`（`multica-ai/andrej-karpathy-skills`） | 常驻自动 | 约束最小改动、先对齐假设与可验证目标 | `--install-skill` 默认安装 |
| **疑难 Bug 定位** | `diagnosing-bugs`（`mattpocock/skills`） | 常驻自动 | 复杂缺陷与性能回退系统排查；快速查调用链用 `/trace` | `--install-skill` 默认安装 |
| **变更双轴审查** | `code-review`（`mattpocock/skills`） | 常驻自动 | 规范 + 需求双轴审查；提交门禁由 `/verify-diff` 兜底 | `--install-skill` 默认安装 |
| **严格 TDD 开发** | `tdd`（`mattpocock/skills`） | 常驻自动 | 核心逻辑红绿重构；提交前由 `verify-changed.sh` 兜底 | `--install-skill` 默认安装 |
| **深模块架构设计** | `codebase-design`（`mattpocock/skills`） | 常驻自动 | 模块边界、深接口与可测性设计；日常改动用 `/spec-change` | `--install-skill` 默认安装 |
| **多步长任务规划** | `/planning-with-files`（`OthmanAdi/planning-with-files`） | 按需 `/skill` | 长链路任务落盘防失忆 | `--install-skill` 默认安装 |
| **前端页面与设计** | `/ui-ux-pro-max`（`nextlevelbuilder/ui-ux-pro-max-skill`） | 按需 `/skill` | UI 设计体系与交互规范；类型/Lint/单测走前端门禁 | 追加 `--with-frontend` |

---

## 📖 方法论与语言专项规范

- **[独立开发者 AI-Native 14 天落地手册](./docs/SOLO_14_DAY_PLAYBOOK.md)**：跑完 `bootstrap-starter.sh` 后的实战执行路线（Day 0 接入与 3 项项目锚点 → 第 1 周 4 步肌肉记忆与两败即停纪律 → 第 2 周线上报错回灌、周五 `/retro` 与 14 天自查清单）。
- **[AI 辅助编码工作流与代码质量验收指南](./docs/AI_CODING_WORKFLOW_AND_QA.md)**：AI 代码典型失效模式、输入硬约束、四层质量漏斗、**执行形态成本金字塔与本地/云端模型路由边界**，以及 **Go + Modern C/C++（FFmpeg/WebRTC/GStreamer/NDK）+ CGO/SWIG + Python + 前端（TS/React/Vue）** 专项规则与门禁配置。

---

## 🧩 可选进阶组件（按需启用，非日常必需）

以下组件仅在特定场景下按需使用，不影响上述核心工作流：

| 组件 | 适用场景 | 入口与文档 |
| :--- | :--- | :--- |
| **多任务 Worktree 并行** | 同时推进多个隔离分支，并切分 `code.diff` / `tests.diff` 防测试作弊 | [`scripts/solo-worktree.sh`](./scripts/solo-worktree.sh) · [`scripts/audit-diffs.sh`](./scripts/audit-diffs.sh) · [Worktree 并行指南](./docs/WORKTREE_WORKFLOW.md) |
| **Supervisor 状态机 + MCP 矩阵** | 需要无人值守多阶段编排、连续失败 3 次熔断、只读巡检/运维 MCP | [`scripts/supervisor.py`](./scripts/supervisor.py) · [`mcp_servers/`](./mcp_servers/) · [Supervisor 指南（归档）](./docs/archive/SUPERVISOR_GUIDE.md) · [终态蓝图](./ai_native.md) |
| **本地统一模型网关（LiteLLM）** | 仅在使用多工具模型入口时部署（OMP / Claude Code / Cursor 直连模型无需此项） | [`configs/litellm.yaml`](./configs/litellm.yaml) · [LiteLLM 网关指南（归档）](./docs/archive/LITELLM_GUIDE.md) |

*(注：若需将上述旧 `.10x/` 进阶套件注入外部项目，可使用 `./install.sh /path/to/project [--mode=full]`；运行本仓库自动化测试：`python3 tests/test_bootstrap_starter.py` 与 `python3 tests/test_ai_native_suite.py`。)*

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
│   ├── SOLO_14_DAY_PLAYBOOK.md         # 核心：独立开发者 AI-Native 14 天实战落地手册
│   ├── AI_CODING_WORKFLOW_AND_QA.md    # 核心：AI 编码工作流与代码质量验收指南 (含 Go/C++/CGO)
│   ├── WORKTREE_WORKFLOW.md            # 进阶：个人多任务 Worktree 并行与反作弊审查指南
│   └── archive/                        # 归档：Supervisor 状态机与 LiteLLM 网关指南
├── mcp_servers/                        # 进阶：轻量 Stdio MCP (biz_inspector / infra_devops)
├── configs/                            # 进阶：litellm.yaml / mcp.json / docker-compose.yml
├── tasks/template.md                   # 进阶：任务契约卡模板
├── ai_native.md                        # 进阶：终态目标蓝图
├── install.sh                          # 进阶：旧 .10x/ 套件注入脚本
└── tests/                              # 自动化验证测试套件（test_bootstrap_starter.py / test_ai_native_suite.py）
```
