# 10x：团队与企业级 AI-Native 研发方案

> 本文档从 [README.md](./README.md) 拆分独立，聚焦**产研团队与企业级安全合规落地**。如果你是独立开发者，请直接查看主文档 [README.md](./README.md)。

---

## 核心方案导航

| 方案分类 | 定位与核心价值 | 核心技术栈 / 工具矩阵 | 核心资产与落地文档 |
| :--- | :--- | :--- | :--- |
| **企业级安全合规**<br>*(Enterprise Edition)* | 面向产研团队的统一安全审计、容器沙盒权限收敛与 CI 反作弊双阶段质量门禁 | **LiteLLM Proxy (PG 审计) + OpenHands 容器沙盒 + CI 门禁** | 📖 [Enterprise 指南](./docs/ENTERPRISE_EDITION_GUIDE.md)<br>🐳 沙盒部署 [`deploy_openhands.sh`](./deploy_openhands.sh)<br>🛡️ 门禁脚本 [`scripts/audit-diffs.sh`](./scripts/audit-diffs.sh)<br>⚙️ 部署配置 [`configs/docker-compose.yml`](./configs/docker-compose.yml) |
| **团队统一模型网关**<br>*(Model Gateway)* | 多租户虚拟 Key、月度预算熔断、PII 脱敏与全量数据库审计 | **LiteLLM Proxy (容器 Compose + PostgreSQL)** | 📖 [LiteLLM 网关指南](./docs/LITELLM_GUIDE.md)<br>⚙️ 统一配置 [`configs/litellm.yaml`](./configs/litellm.yaml)<br>🐳 容器栈 [`configs/docker-compose.yml`](./configs/docker-compose.yml) |
| **团队工程规范与业界参考**<br>*(Team Governance)* | 团队 PR 硬门禁、10 分钟 Review 清单、业界多 Agent 架构选型 | **PR Diff 门禁 + 架构边界检查 + CI AI 预审** | ✅ [AI 编码工作流与 QA 指南（第五节）](./docs/AI_CODING_WORKFLOW_AND_QA.md)<br>🔍 [业界剖析：腾讯 LoopForge 选型参考](./docs/LOOPFORGE_ANALYSIS.md)<br>📑 [团队协作演进方案](./research/level5-workflows/TEAM_EDITION.md) |

---

## 企业级三大管控体系

1. **统一模型网关（LiteLLM Proxy + PostgreSQL 审计）**：统一下发团队虚拟 Key，设定月度预算封顶与 PII 脱敏，全量录制 Prompt 与 Token 消耗。
   ```bash
   docker compose -f configs/docker-compose.yml up -d
   ```
2. **容器沙盒隔离（OpenHands Sandbox）**：通过 [`deploy_openhands.sh`](./deploy_openhands.sh) 将 Agent 执行限制在非 root 容器内部，阻断宿主机越权与内网横向渗透。
3. **CI/CD 反作弊双阶段质量门禁**：在 GitHub Actions / GitLab CI 中调用 [`scripts/audit-diffs.sh`](./scripts/audit-diffs.sh)，严格将业务改动（`code.diff`）与单测改动（`tests.diff`）物理切分，严防 Agent 恶意削弱断言。
