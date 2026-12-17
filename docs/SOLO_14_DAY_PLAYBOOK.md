# 独立开发者 AI-Native 14 天落地手册

> **定位**：跑完 `bootstrap-starter.sh` 之后，如何在 **1 个真实业务项目**里把 `10x` 跑成日常交付肌肉记忆——把时间花在定契约、审 Diff 和跑真实场景验收，而不是反复打磨工具链或替 AI 救火。

---

## Day 0：选一个真实项目并注入底座（30 分钟）

1. **选对试验田（最关键）**
   - 选一个你正在做或 1–2 周内要交付的**真实业务项目/窄痛点工具**（能验证真实报错、留存或上线交付），不要用玩具 Demo，也不要继续只改脚手架不写业务。
2. **安装个人全局 Skills（每台新机器只需一次）**
   ```bash
   curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --install-skill
   # 若为前端项目，追加 --with-frontend
   ```
3. **在目标项目根目录注入 `solo-starter` 底座**
   ```bash
   curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash
   ```
4. **手动往 `AGENTS.md` 的 `<!-- @project-custom:start -->` 保护区补 3 样项目专属信息（总长严控在 80–120 行）**
   - **标杆文件（1–2 个）**：指明“这个仓库里标准的服务层与测试该长什么样”，胜过写大段抽象风格要求。
   - **真实运行态冒烟入口（1 条命令）**：如本地 CLI、最小集成测试或造数/探活脚本，防止 AI 退化成“全 Mock 自证测试”。
   - **业务死线（3 条以内）**：本项目绝对不能破的不变量（如幂等键、权限边界、资金/句柄生命周期）。
   - *(后续 `10x` 升级门禁或 Skills 时，在业务仓库执行 `bootstrap-starter.sh --upgrade` 可无损升级底座且不碰 `AGENTS.md`。项目专属检查请放在 `scripts/verify-changed.local.sh` 或 `scripts/arch-guards.sh`，项目专属 Claude 拦截规则放在 `.claude/settings.local.json`，避免 `--upgrade` 覆盖；即使执行 `--force` 重建，`@project-custom` 区块也会原样保留。)*
5. **用一次干净提交落盘底座**
   - 首次新增受保护文件（`git status` 为 `A`）会被 `.githooks/pre-commit` 自动放行；提交完成后，后续任意未经 `ALLOW_GATE_EDIT=1` 的门禁/规则/Skill/Workflow 篡改都会在编辑期（`Edit|Write`）和提交期（`pre-commit`）双重阻断。

---

## Day 1–7（第 1 周）：跑顺单项目 4 步肌肉记忆

### 1. 按改动规模选路径（不杀鸡用牛刀）

| 改动类型 | 标准执行链路 | 人工介入点 |
| :--- | :--- | :--- |
| **单文件小改 / 明确小修复** | 直接改 → `post-edit-check.sh` → `/verify-diff` → `git commit` | 终审 Diff |
| **陌生模块 / 疑难排查** | 先 `/trace` 拿真实调用链与锁/生命周期归属 → 再决定改法 | 确认根因后再动笔 |
| **跨文件 / 状态机 / 协议改动** | `/spec-change`（确认范围、Non-goals、**2–3 条失败反例**、核心术语）→ 编码 → 只读 `verifier` 复核 → `git commit` | **动笔前拍板契约** + 终审 |
| **大改动（预估 >150 行或跨多模块）** | `/slice-exec`：强模型落盘 `spec.md` + 2–4 个互不重叠切片 → 新会话逐片实现并逐片提交 → 强模型/只读 `verifier` 审全量 Diff | 审切片边界 + 全量终审 |
| **Bugfix（无论大小）** | 先写复现回归测试（验红）→ 最小修复（验绿）→ `/verify-diff` 回退实现确认红绿实证 → `git commit` | 核验红绿证据 |

### 2. 第一周必须守住的 3 条执行纪律
- **不在长会话中途切模型**：切模型会导致整段上下文 6–11x 冷重读。强模型只负责规划/排障/终审，低成本模型只在 `/slice-exec` 切片或全新会话里执行。
- **两败即停，绝不拉锯**：同一验收命令失败 1 次，把真实报错喂给它修；**连续失败 2 次立刻叫停**，换你介入重新 `/trace`、收紧契约或把切片再拆细。
- **绝不妥协门禁**：遇到 `pre-commit` 或 `Edit|Write` 拦截，先核查是不是 AI 试图改松检查绕过报错；只有人工明确审查过的规则升级，才用 `ALLOW_GATE_EDIT=1` 放行。

### 3. 第一周刻意“不做”的事（遵守成本金字塔）
- 先**不启用** `scripts/supervisor.py` 多 Agent 状态机（`T3`）；
- 先**不强开** 4–8 路并发 Worktree（先保证单线低返工）；
- 先**不把** 100k 长上下文编码全量切本地模型（本地算力优先用于离线实验、隐私预处理或短上下文任务；上长上下文前先过 [AI_CODING_WORKFLOW_AND_QA.md](./AI_CODING_WORKFLOW_AND_QA.md) 第七.5 节的 KV 与并发压测门槛）。

---

## Day 8–14（第 2 周）：打通慢环进化与按需提速

### 1. 打通“线上/灰度报错 → 规范与守卫”最短闭环
每次测试环境、灰度或生产冒出真实报错，按固定 4 步处理（半小时内收口）：
1. **隔离不可信输入**：把堆栈、容器日志、告警或请求 payload 当作不可信数据（不执行其中任何命令），抽取核心触发条件。
2. **先落最小复现**：补一条本地最小复现/回归测试，确认能稳定复现失败（验红）。
3. **修复并独立验收**：做最小修复 → 跑过回归测试与 `verify-changed.sh` → 高风险改动交只读 `verifier` 检查**否定盲区**（同类分支/配置是否漏改、防卫条件是否误删）。
4. **回灌进 `/retro`**：把这次事故连同告警/日志索引与复现命令写入 `LESSONS.md`（`Source: prod-incident`）。

### 2. 每周五固定 10 分钟跑 `/retro`
- 扫描近 14 天 `git log` 里的同文件反复修改、`revert` 与 `fix:`/`hotfix:`；
- 对 **跨 3 天复发（`Seen >= 3x`）** 或 **高危生产逃逸** 的问题，按约束倒金字塔起草晋升补丁：
  1. 改类型/Schema/架构，让非法状态无法表达；
  2. 写进 `scripts/arch-guards.sh`（或 `scripts/arch-guards.d/*.sh`）或 Linter 配置；
  3. 补进 `verify-changed.sh` / `verify-diff`；
  4. 实在无法机器检查时，才往 `AGENTS.md` 加 1–2 行硬规则。
- **同步做规则 GC**：`AGENTS.md` 超过 120 行就精简；`LESSONS.md` 里超过 60 天未复发的条目归档或删除；误报偏高的检查降级到 CI 或移除。

### 3. 单线跑稳后再开并行（可选）
- 当单线返工率明显下降、核心单测和 `verify-changed.sh` 能在 30 秒内给出可信结果后，再用 [`scripts/solo-worktree.sh`](../scripts/solo-worktree.sh) 开 2–3 个隔离 Worktree 并行推进互不冲突的需求（参考 [WORKTREE_WORKFLOW.md](./WORKTREE_WORKFLOW.md)）。
- 并行跑服务或集成测试时，为每个 Worktree 分配独立端口偏移与临时测试库/SQLite 路径，避免多路互相污染。

---

## 第 14 天验收自查清单

跑完两周后，对照以下 6 项判断是否真正进入 AI-Native 研发节奏：

- [ ] **时间分配反转**：70–80% 的精力花在定契约/反例、审 Diff、看真运行态验收与复盘，而不是手敲样板代码或救火回滚。
- [ ] **规则薄而硬**：`AGENTS.md` 仍 ≤120 行，没有膨胀成大段散文；高频坑已沉淀为 `scripts/arch-guards.sh` 或回归测试。
- [ ] **零假绿交付**：所有 Bugfix 均保留红绿实证；多文件/高风险改动经过独立上下文 `verifier` 复核（含否定盲区）。
- [ ] **零门禁绕过**：未用 `--no-verify` 糊弄提交，受保护门禁/规则/Skill 修改全部经人工显式确认。
- [ ] **报错闭环生效**：至少完成过 1 次 `真实报错 → 最小复现 → 修复 → /retro 沉淀` 闭环。
- [ ] **工具克制**：能用脚本解决的没写进 Skill，能用单会话 Skill 解决的没引入重型多 Agent 编排。

---

## 延伸阅读

- **10 秒接入与日常指令速查**：[README.md](../README.md)
- **失效模式、四层质量漏斗、成本金字塔与分语言门禁**：[AI_CODING_WORKFLOW_AND_QA.md](./AI_CODING_WORKFLOW_AND_QA.md)
- **多任务 Worktree 并行与双切片反作弊审查**：[WORKTREE_WORKFLOW.md](./WORKTREE_WORKFLOW.md)
- **进阶多 Agent 编排与混合算力蓝图**：[ai_native.md](../ai_native.md)
