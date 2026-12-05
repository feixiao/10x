# 10x：独立开发者 AI-Native 研发落地方案

本项目聚焦**独立开发者（Solo Developer）**如何用现成工具构建高确定性、低成本的 AI-Native 软件工程闭环。

> 🏢 团队与企业级安全合规方案（OpenHands 沙盒、PostgreSQL 全量审计、CI 门禁）已拆分为独立文档：[ENTERPRISE_README.md](./ENTERPRISE_README.md)。

---

## 核心方案导航

| 方案分类 | 定位与核心价值 | 核心技术栈 / 工具矩阵 | 核心资产与落地文档 |
| :--- | :--- | :--- | :--- |
| **1. 跨工具规则与门禁脚手架**<br>*(Solo Starter)* | 以 `AGENTS.md` 为唯一规则源，一键为任意项目注入格式化、静态检查与防作弊 Git 门禁 | **AGENTS.md + Skills (`trace`/`spec-change`/`verify-diff`) + Pre-commit** | 📦 模板目录 [`templates/solo-starter/`](./templates/solo-starter/)<br>⚡ 全局初始化 Skill [`init-solo-starter`](./templates/skills/init-solo-starter/SKILL.md)<br>✅ [AI 编码工作流与质量验收指南](./docs/AI_CODING_WORKFLOW_AND_QA.md) |
| **2. 个人并行工作车间**<br>*(Solo Edition)* | 单兵多任务 Git Worktree 物理隔离并行、TDD 单测自愈、8:2 本地/云端算力分流 | **Aider + LiteLLM + 本地 LMStudio + Git Worktree** | 📖 [Solo Edition 指南](./docs/SOLO_EDITION_GUIDE.md)<br>🛠️ 调度器 [`scripts/solo-worktree.sh`](./scripts/solo-worktree.sh)<br>⚙️ 配置 [`configs/.aider.conf.yml`](./configs/.aider.conf.yml) |
| **3. 主控状态机与 MCP 矩阵**<br>*(Blueprint & Engine)* | 4 专职角色状态机调度 + 连续失败 3 次熔断保护 + 只读业务/运维安全 MCP | **Supervisor 状态机 + 熔断器 + Stdio MCP** | 📖 [目标蓝图文档](./ai_native.md)<br>📘 [Supervisor 落地指南](./docs/SUPERVISOR_GUIDE.md)<br>🕹️ 主控调度器 [`scripts/supervisor.py`](./scripts/supervisor.py)<br>🔌 MCP 矩阵 [`mcp_servers/`](./mcp_servers/) |
| **4. 统一本地模型网关 *(可选)***<br>*(Model Gateway)* | 仅在需要 Aider 8:2 混合分流或统一多个工具入口时使用；OMP/Claude Code/Cursor 可直连模型无需部署 | **LiteLLM Proxy (本地常驻)** | 📖 [LiteLLM 网关指南](./docs/LITELLM_GUIDE.md)<br>⚙️ 统一配置 [`configs/litellm.yaml`](./configs/litellm.yaml) |
| **5. 实战与演进指南**<br>*(Guides)* | 从结对辅助到系统化工程流的演进路径与日常上手 SOP | **契约卡 + 隔离车间 + 反作弊审计** | 💡 [实战上手指南](./docs/PRACTICAL_WORKFLOW_GUIDE.md)<br>📑 [协同阶梯演进方案研究](./docs/AI_COLLABORATION_LEVELS.md) |

---

## ⚡ 快速接入到其他项目

### 方式 A：一行命令远程接入（免 clone，自动探测技术栈）
在任意目标项目根目录执行：
```bash
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash
```
- 自动识别 Go / C++(CMake/GN) / Rust / Python 并裁剪 `AGENTS.md` 命令，已存在文件默认跳过不覆盖（加 `-s -- --force` 强制覆盖）。
- 新机器一键安装全局 `/init-solo-starter` Skill：
```bash
curl -fsSL https://raw.githubusercontent.com/feixiao/10x/main/scripts/bootstrap-starter.sh | bash -s -- --install-skill
```

### 方式 B：通过全局 Skill 初始化
在已安装全局 Skill 的机器上，直接在任意新项目里输入 `/init-solo-starter`。
### 方式 C：脚本一键注入
```bash
# 仅安装 Solo 多任务 Worktree 并行调度器与配置（集中收敛至 .10x/）
./install.sh /path/to/my-other-project

# 全量安装（包含 Supervisor 状态机 + MCP 矩阵 + Solo 工作车间）
./install.sh /path/to/my-other-project --mode=full
```

---

## 常用工作流速查

### 1. Solo Worktree 多任务并行
```bash
# (可选) 仅在使用 Aider 8:2 混合分流时需要启动本地网关
# litellm --config configs/litellm.yaml --port 4000

# 2. 拉起隔离车间并启动 Aider 自动跑测
./scripts/solo-worktree.sh start 101-auth "pytest tests/"
./scripts/solo-worktree.sh status

# 3. 切分业务改动与测试改动，防作弊审查
./scripts/solo-worktree.sh audit 101-auth

# 4. 合入后安全销毁车间
./scripts/solo-worktree.sh close 101-auth
```

### 2. Supervisor 状态机调度
```bash
python3 scripts/supervisor.py create --task-id TASK-101 --title "JWT鉴权中间件" --test-cmd "pytest tests/"
python3 scripts/supervisor.py step --task-id TASK-101
python3 scripts/supervisor.py status --task-id TASK-101
```

### 3. 自动化测试
```bash
python3 tests/test_ai_native_suite.py
```

---

## 目录结构

```
.
├── README.md                           # 独立开发者核心方案总览
├── ENTERPRISE_README.md                # 团队与企业级安全合规方案（已拆分）
├── install.sh                          # 外部工程一键安装快捷入口
├── ai_native.md                        # AI-Native 超级个体终态目标蓝图
├── templates/
│   ├── solo-starter/                   # 跨工具规则、Skills 与 Git/编辑器 Hooks 脚手架
│   └── skills/init-solo-starter/       # 一键初始化任意项目的全局 Skill
├── docs/
│   ├── AI_CODING_WORKFLOW_AND_QA.md    # AI 辅助编码工作流与代码质量验收指南
│   ├── PRACTICAL_WORKFLOW_GUIDE.md     # 实战上手指南
│   ├── SOLO_EDITION_GUIDE.md           # Solo Edition 落地指南
│   ├── SUPERVISOR_GUIDE.md             # 主控状态机落地指南
│   ├── LITELLM_GUIDE.md                # 统一模型网关实战指南
│   └── AI_COLLABORATION_LEVELS.md      # 协同阶梯演进方案研究
├── scripts/
│   ├── solo-worktree.sh                # 多任务 Git Worktree 物理隔离调度器
│   ├── supervisor.py                   # 主控状态机调度器 (四角色 + 熔断保护)
│   └── audit-diffs.sh                  # 双阶段防测试篡改差异分离脚本
├── mcp_servers/                        # 轻量标准 MCP (biz_inspector / infra_devops)
├── configs/                            # litellm.yaml / mcp.json / .aider.conf.yml
├── tasks/template.md                   # 原子任务契约卡模板
└── tests/test_ai_native_suite.py       # 自动化验证测试套件
```
