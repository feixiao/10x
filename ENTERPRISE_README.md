# 10x：团队与企业级 AI-Native 研发方案

> 本文档从 [README.md](./README.md) 拆分独立，聚焦**产研团队与企业级安全合规落地**（解决代码资产泄露、生产高危越权、测试作弊注入与团队账单失控）。如果你是独立开发者，请直接查看主文档 [README.md](./README.md)。

---

## 核心方案导航

| 方案分类 | 定位与核心价值 | 核心技术栈 / 工具矩阵 | 核心资产与参考文档 |
| :--- | :--- | :--- | :--- |
| **企业级安全合规**<br>*(Enterprise Edition)* | 统一安全审计、容器沙盒权限收敛与 CI 反作弊双阶段质量门禁 | **LiteLLM Proxy (PG 审计) + OpenHands 容器沙盒 + CI 门禁** | 🐳 沙盒部署 [`deploy_openhands.sh`](./deploy_openhands.sh)<br>🛡️ 门禁脚本 [`scripts/audit-diffs.sh`](./scripts/audit-diffs.sh)<br>⚙️ 部署配置 [`configs/docker-compose.yml`](./configs/docker-compose.yml) |
| **团队统一模型网关**<br>*(Model Gateway)* | 多租户虚拟 Key、月度预算熔断、PII 脱敏与全量数据库审计 | **LiteLLM Proxy (容器 Compose + PostgreSQL)** | 📖 [LiteLLM 网关指南（归档）](./docs/archive/LITELLM_GUIDE.md)<br>⚙️ 统一配置 [`configs/litellm.yaml`](./configs/litellm.yaml)<br>🐳 容器栈 [`configs/docker-compose.yml`](./configs/docker-compose.yml) |
| **语言专项 CI 门禁**<br>*(Language Gates)* | Go/C++/CGO 与 Python/前端 差异化静态/动态 CI 门禁配置 | **Sanitizer / Race / Typecheck / Lint 门禁** | ✅ [AI 编码工作流与 QA 指南](./docs/AI_CODING_WORKFLOW_AND_QA.md) |

---

## 一、 企业级四大防线架构

```mermaid
graph TD
    Dev["工程师 / 业务提单"] -->|"1. 创建 Issue / 派发任务"| GitPlatform["GitLab / GitHub"]
    GitPlatform -->|"2. 调度执行"| Sandbox["OpenHands 沙盒容器集群 / DevContainer"]

    subgraph DMZ ["企业安全隔离区 (DMZ)"]
        Sandbox -->|"模型调用 (统一受控出口)"| LiteLLMProxy["企业 LiteLLM Proxy 网关"]
        LiteLLMProxy -->|"团队虚拟 Key 鉴权"| AuditDB[("PostgreSQL 全量审计库")]
        LiteLLMProxy -->|"PII 过滤 / 敏感字段脱敏"| AIProviders["云端旗舰 API / 企业私有 vLLM 算力池"]

        Sandbox -->|"业务巡检 (只读权限)"| MCPGateway["受控 MCP 统一服务"]
        MCPGateway -->|"只读从库 / 镜像库"| StagingDB[("只读脱敏数据环境")]
    end

    Sandbox -->|"3. 提交 Pull Request"| CI["企业 CI/CD 自动化门禁"]

    subgraph Pipeline ["CI 强制验收流水线"]
        CI -->|"静态分析"| Sonar["SonarQube / Detekt / Linter"]
        CI -->|"物理隔离切分"| AuditGate["audit-diffs.sh 差异分离检查"]
        AuditGate -->|"阻断报警"| TamperCheck["测试篡改与削弱扫描"]
    end

    CI -->|"4. 全绿放行"| TechLead["Tech Lead 人工双人复核合入"]
```

---

## 二、 核心管控系统实施

### 1. 统一模型安全网关 (LiteLLM Proxy + PostgreSQL 审计)
企业**严禁工程师直接在本地配置裸 API Key**。所有 Agent 统一指向企业内网网关（多租户详细配置见 [LiteLLM 网关指南](./docs/archive/LITELLM_GUIDE.md)）：

```bash
docker compose -f configs/docker-compose.yml up -d
```

- **团队虚拟 Key 与预算限额**：按组生成独立 Virtual Key 与月度预算封顶（如 `$500/月`），超额自动拦截。
- **审计追踪与全量录制**：请求的 Prompt、代码片段与 Token 消耗全部落库 PostgreSQL。
- **PII 与敏感信息拦截**：在网关启用脱敏中间件，拦截密钥、身份证号、手机号及内网 IP。

### 2. 容器沙盒隔离（严禁宿主机直接执行 Agent 命令）
- 使用根目录 [`deploy_openhands.sh`](./deploy_openhands.sh) 一键拉起 Docker 沙盒容器。
- **权限收敛**：非 root 用户运行；仅挂载当前分支工作区，禁止挂载宿主机根目录或 SSH 密钥；出网仅放行企业内部镜像源与内网网关。

### 3. 受控只读 MCP 矩阵服务
- **数据库 MCP**：仅对接脱敏只读从库，并在代码层硬编码拦截 `DROP`、`TRUNCATE`、`UPDATE`、`DELETE`。
- **日志排查 MCP**：对接只读账号（ElasticSearch / Loki），截断超长输出，避免上下文撑爆与凭据泄露。

### 4. CI/CD 自动化反作弊质量门禁
在 GitHub Actions / GitLab CI 中调用 [`scripts/audit-diffs.sh`](./scripts/audit-diffs.sh)，将业务改动（`code.diff`）与单测改动（`tests.diff`）物理切分：

```yaml
name: AI Quality & Anti-Tamper Gate

on:
  pull_request:
    branches: [ main, develop ]

jobs:
  audit-gate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Run Test-Tamper Separation Check
        run: |
          bash scripts/audit-diffs.sh origin/${{ github.base_ref }}...HEAD .ci_audit
          if [ -s .ci_audit/tests.diff ] && [ -s .ci_audit/code.diff ]; then
            echo "⚠️ 此 PR 同时修改了业务实现与单测文件，请重点审阅 .ci_audit/tests.diff"
          fi

      - name: Run Deterministic Tests
        run: npm test || pytest || go test -race ./...
```

---

## 三、 企业实施三步走路线图

| 实施阶段 | 核心任务 | 交付物与检验标准 |
| :--- | :--- | :--- |
| **第 1 阶段：集中收口 (Week 1~2)** | 部署统一 LiteLLM Proxy，收回散落在个人电脑的 API Key | 所有团队通过内网网关接入，获得统一用量看板与预算告警 |
| **第 2 阶段：沙盒与规则下发 (Week 3~4)** | 推广仓库级 `AGENTS.md` 规范模板，部署 OpenHands / DevContainer | 杜绝裸机高危 Shell 操作，统一团队代码风格与构建指令 |
| **第 3 阶段：CI 自动化防线 (Week 5~6)** | 在核心业务仓库 CI 中加入 `audit-diffs.sh` 门禁与覆盖率卡点 | 自动拦截测试断言篡改行为，形成可审计的 AI 交付报告 |
