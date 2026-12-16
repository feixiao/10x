# AI 辅助编码工作流与代码质量验收指南

**一句话看懂这套工作流**：动笔前先用**规则文件**定死接口和底线（避免 AI 自由发挥写跑偏），写代码时靠**自动钩子脚本**硬拦误改关键文件、自动格式化并强制跑过单测（防止 AI 偷懒作弊或留低级错），写完再让**全新视角的独立 AI** 专门挑刺（避免同一个 AI 自卖自夸、提前抓出隐蔽 bug），最后**人工只需把关核心逻辑与架构**，省时省力交付高质量代码。

| 阶段 | 用了什么技巧 | 解决什么痛点 / 带来什么好处 |
| :--- | :--- | :--- |
| **1. 写之前** | 把项目规矩写进 `CLAUDE.md` 规则文件，每次先定好接口和“不准干什么” | 不用每次重复嘱咐，AI 不会瞎造轮子或改歪方向 |
| **2. 写的时候** | 挂自动脚本（Hooks）：改前拦禁区文件、改后自动排版、交卷前强跑类型和单测 | AI 会忘规矩，但绕不过脚本报错——防止误改敏感文件、删测试作弊、留低级报错 |
| **3. 写完之后** | 另开一个**没看过聊天记录的新 AI**，只看代码改动（Diff）专门找致命 bug | 同一个 AI 审自己写的代码容易“自卖自夸”，换个陌生视角能提前抓出隐蔽边界和并发问题 |
| **4. 最终交付** | 机械问题全被前面拦掉了，人只审核心业务逻辑、边界和架构 | 不用逐行盯格式和语法，审查省力且线上质量稳 |

> **核心结论**：AI 写代码在局部语法和 happy path 上极强，但在不变量、失败语义、边界条件和架构演进上极不敏感。用好 Claude 等工具的关键是**把模糊需求收窄为硬约束**；验收质量的关键是**建立分层拦截流水线，把人工注意力只留在契约、边界与架构上**。

---

## 一、核心心智模型：AI 代码的典型失效模式

传统人工写代码容易出低级语法或漏考虑明显分支；AI 写代码恰恰相反——**看起来极其工整、CI 往往全绿，但缺陷藏在语义层和长期演化层**：

- **自证测试（Tautology Tests）**：测试和实现一起生成，核心依赖全被 mock，或直接复制实现公式断言内部调用，测试通过不代表契约正确。
- **静默吞错与防御性垃圾**：没理清数据契约时，习惯性加宽泛 `try/catch` 或 `if (!x) return null/[]`，把上游 bug 掩盖成静默脏数据。
- **过度抽象与重复造轮子**：不了解仓库已有工具，重写一套 helper；为一个调用点抽出多层 Factory / Wrapper / Manager。
- **隐蔽性能退化**：循环内 IO（N+1）、热路径多余深拷贝/序列化、无界缓存或协程泄漏。
- **Diff 污染**：顺手“美化”无关代码、留兼容 shim、`TODO` 占位或死分支。

**原则**：不要指望通过更长的自然语言 prompt 消除这些问题；必须用**静态规则 + 物理 Hook + 独立上下文对抗审查**闭环兜底。

---

## 二、编码阶段：输入控制决定输出上限

1. **契约与不变量先于实现**
   - 动笔前给出三项硬输入：**接口签名与数据结构**、**必须成立的不变量**（幂等、顺序、错误语义、并发安全）、**非目标与禁改范围**。
   - 涉及状态机、并发、跨模块协议或 schema 变更时，先输出设计（数据流、失败路径、改动文件清单），人工确认后再写代码，避免在 500 行 diff 上做架构返工。
2. **用仓库规则固化品味**
   - 把项目约定写进版本受控的 `CLAUDE.md` / `AGENTS.md`，不要每次在对话里重复口述。
   - 指定 1–2 个仓库内的**标杆文件**作为风格参照，比写大段抽象规范更有效。
3. **垂直切片 + 可执行闭环**
   - 每次只切一个可独立验证的最小垂直切片，控制单次改动在人工 5–10 分钟可审完的体量。
   - 给模型真实的本地反馈命令（typecheck、定向单测、最小复现脚本），并明令：**测试失败只能修根因，禁止改弱断言或加特判绕过**。
4. **严格上下文隔离**
   - 探索、实现、Review 分离上下文。同一会话内让模型自审刚写的代码存在严重确认偏误，Review 必须切到零历史上下文的独立会话。

---

## 三、个人自动化流水线（Rules + Hooks + 子 Agent Review）

```mermaid
flowchart LR
    Spec[契约与边界] --> Impl[主 Agent 编码]
    Impl --> PostHook[PostToolUse: 毫秒级格式化与单文件快检]
    PostHook -->|报错回流| Impl
    PostHook --> PreHook[Stop/Pre-commit: 类型检查、定向测试与静态门禁]
    PreHook -->|失败阻断| Impl
    PreHook --> SubReview[独立 Subagent 审 Diff]
    SubReview -->|P0/P1 缺陷| Impl
    SubReview --> Human[人工终审并提 PR]
```

### 1. Rules 层：`CLAUDE.md` / `AGENTS.md`

根目录规则控制在 **80–120 行内**（过长会显著稀释遵循率），模块专属不变量下沉到对应子目录的 `CLAUDE.md`。

**精简模板**：

```markdown
# Project Rules

## Commands (Verification)
- Format & lint single file: `<cmd>`
- Typecheck: `<cmd>`
- Targeted unit test: `<cmd>`

## Architecture Boundaries
- `domain/` MUST NOT import `infra/` or `api/`.
- All external IO goes through `pkg/client/`; never instantiate raw HTTP/DB clients inline.

## Hard Bans
- No silent fallbacks: never swallow errors in `catch` to return `null`/`[]`/defaults unless specified by contract.
- No type escapes (`as any`, `@ts-ignore`, `nolint`, `# type: ignore`) without inline justification.
- No new third-party dependencies without explicit approval.
- No speculative abstractions (factories/wrappers) for a single call site.
- Never weaken, skip, or delete failing assertions to make tests pass.

## Reference Implementations
- Service & error handling style: `src/orders/service.ts`
- Test style (contract-driven, minimal mocks): `src/orders/service.test.ts`
```

### 2. Hooks 层：把口头约定变成物理阻断

模型会忘 Rule，但绕不过 Hook 的物理阻断（Claude Code 中**仅退出码 `exit 2` 才阻断执行并将 stderr 回流给模型**，`exit 1` 仅作非阻断报错）。按时机拆三层：

| 阶段 | 触发点 | 执行内容 | 耗时预算 | 目标 |
| :--- | :--- | :--- | :--- | :--- |
| **防破坏** | `PreToolUse`（覆盖 `Edit\|Write\|Bash`） | 拦截禁区文件修改（lockfile、CI、生产 migration、鉴权核心）、高危/绕过类 Bash 命令，以及写入新增 `.skip` / lint 逃逸标记 | < 200ms | 防止静默篡改边界、绕过门禁与测试作弊 |
| **即时反馈** | `PostToolUse`（仅写/改工具） | 仅对变更文件执行毫秒级 formatter / 单文件语法快检（**不做跨文件 typecheck 或重型静态分析**，避免多文件重构中间态误报风暴） | < 1–3s | 即时修正格式与语法，不阻塞多文件重构 |
| **收尾门禁** | `Stop` Hook 或 `pre-commit` | 增量 typecheck + 关联 diff 的定向单测 + 重型静态分析 + 基于完整 `git diff` 的删断言/循环依赖扫描（须防 `Stop` 死循环） | < 30s | 保证最终交付物静态与行为可信 |

> **注意**：绝不把耗时数分钟的全量 E2E 塞进本地 hook，否则工程师很快会习惯性 `--no-verify` 绕过全部检查。

**Hook 检查脚本要点**（示例逻辑）：
- `PreToolUse`：必须同时覆盖 `Edit|Write` 与 `Bash`（防止通过 `sed -i` / `python -c` / `go get` 改写受保护文件绕过检查）；命中受保护路径或新增 `\.skip\(|xit\(|@pytest\.mark\.skip` 等逃逸标记时，把精简原因写到 stderr 并以 **`exit 2`** 阻断。“删除已有断言”仅靠单次 `Edit` 片段误报过高，放到 `Stop` / `pre-commit` 结合完整 `git diff` 判定。
- `PostToolUse`：从 stdin JSON 取到被修改路径 → 仅对代码文件跑毫秒级 formatter / 单文件快检 → 报错写 stderr（需回流模型修正时 `exit 2`）。
- `Stop`：先读取 stdin JSON 的 `stop_hook_active` 字段（处于续跑态且达到重试上限时放行并交由人工，防止 flaky test 或环境缺失引发死循环）；再执行类型检查、定向单测与完整 diff 静态门禁，失败时写 stderr 并 `exit 2` 阻断结束。

### 3. 独立 Subagent Review 层：对抗式审 Diff

主 Agent 跑完本地门禁后，拉起一个**只读、无前序对话历史**的 Reviewer Subagent。

- **输入仅给三项**：
  1. `git diff <base>`
  2. 本次任务的契约、不变量与非目标摘要
  3. 改动涉及的上下游接口定义（按需读取）
- **高风险改动并行拆分**：涉及鉴权、资金、外部输入解析时，同时跑一个通用工程 Reviewer + 一个安全专项 Reviewer，合并去重后交主 Agent 修复。

**对抗式 Review Prompt 模板**：

```markdown
You are an adversarial code reviewer. You did NOT write this code.
Review ONLY the provided diff against the stated contract and invariants.

Focus strictly on high-confidence P0/P1 defects:
1. Broken invariants, state corruption, or silent error swallowing / fallback.
2. Edge cases: empty/null inputs, bounds, concurrency races, reentrancy, cancellation, resource leaks.
3. Performance regressions: N+1 IO, unbounded growth, avoidable hot-path allocations.
4. Test fraud: tests mocking the core logic under test, testing implementation details, or skipping failure paths.

Output rules:
- Report ONLY concrete bugs with: `[P0|P1] file:line`, exact trigger scenario / counterexample, and observable impact.
- Do NOT comment on formatting, naming preferences, style nitpicks, or praise.
- If no P0/P1 defects exist, output `LGTM (no blocking issues found)`.
```

---

## 四、代码质量验收四层漏斗

| 层级 | 手段 | 拦截的 AI 典型缺陷 | 负责人 |
| :--- | :--- | :--- | :--- |
| **L1 静态门禁** | strict typecheck、lint、未使用导出、循环依赖、SAST、secret 扫描 | 幻觉 API、类型逃逸、死代码、低级安全漏洞 | 本地 Hook + CI |
| **L2 行为验证** | **先审测试再跑测试**；边界/错误路径用例；真实依赖集成冒烟 | 自证测试、过度 mock、只测 happy path、回归 | 自动化 + 人工审测试 |
| **L3 语义与架构审查** | 按高杠杆清单审 Diff（不逐行审语法） | 吞错、脏状态、N+1、并发竞争、造轮子、过度抽象 | 人工（核心杠杆） |
| **L4 对抗式交叉评审** | 零上下文 Subagent / CI AI 预审（仅 P0/P1） | 人工易遗漏的隐蔽边界与安全漏洞 | 独立 Agent + 人工裁决 |

---

## 五、技术栈落地示例：Go + Modern C/C++（音视频/RTC）+ CGO/SWIG

面向 **Go（高并发微服务/分布式中间件）+ Modern C/C++（FFmpeg/WebRTC/GStreamer/Android NDK）+ CGO/SWIG 桥接**的技术栈，通用 Web/CRUD 规则无法覆盖核心风险（内存与句柄泄漏、数据竞争、实时线程阻塞、PTS/时钟回绕、Goroutine 泄漏、跨 CGO 生命周期错配），必须按语言边界拆分层级并绑定对应的 Sanitizer / Race 检测器。

### 1. 规则目录分层（按路径条件加载，避免上下文污染）

```text
~/.claude/CLAUDE.md              # 个人全局（≤40行）：通用工程铁律
<repo>/CLAUDE.md                 # 仓库根（≤80行）：构建入口、目录依赖、标杆文件
<repo>/.claude/rules/
  ├── cpp-media.md               # paths: **/*.{c,cc,cpp,h,hpp}
  ├── go-backend.md              # paths: **/*.go
  ├── cgo-bridge.md              # paths: **/*cgo*, **/*.i, **/bridge/**
  └── proto-api.md               # paths: **/*.proto, **/*.api
<repo>/.claude/settings.json     # Hooks 路由配置
```

### 2. 分语言核心 Rules（`.claude/rules/`）

#### `cpp-media.md`（Modern C++ / FFmpeg / WebRTC / GStreamer / NDK）
- **资源所有权强制 RAII**：FFmpeg 裸对象（`AVFrame` / `AVPacket` / `AVFormatContext` / `AVCodecContext` / `SwsContext` / `SwrContext`）一律封装进自定义 `std::unique_ptr<T, Deleter>`；循环复用前必须 `av_packet_unref` / `av_frame_unref`；GStreamer 显式标注 `transfer full / floating / none`。
- **实时音视频热路径红线**：采集/渲染回调、RTP 收发、编解码线程内**禁止**阻塞 IO、重锁竞争、逐帧 `malloc`/`new`/`std::vector` 扩容、同步写盘日志；帧缓冲用预分配对象池或 ring buffer，禁止多余整帧 `memcpy`。
- **时间基与协议回绕**：严禁混用 `AVRational` time_base（stream / codec / 90kHz RTP / ms）；所有换算走 `av_rescale_q`；必须处理 `AV_NOPTS_VALUE` 以及 RTP 16-bit seq / 32-bit timestamp 回绕。
- **编解码状态机**：FFmpeg 必须走完整的 `avcodec_send_packet` / `avcodec_receive_frame` 循环，严格区分 `AVERROR(EAGAIN)`、`AVERROR_EOF` 与真错误；EOF 时必须 flush 排空缓冲帧。
- **JNI / Android NDK**：严禁跨线程缓存 `JNIEnv*`；子线程经 `JavaVM::AttachCurrentThread` 获取并在退出前 Detach；循环内 `LocalRef` 必须 `DeleteLocalRef`。
- **安全与步长计算**：禁止裸 `new`/`delete`；步长（`linesize` / stride）与缓冲区偏移计算禁止有符号/无符号隐式窄化，关键返回值标 `[[nodiscard]]`。

#### `go-backend.md`（Go / Kratos / Go-Zero / gRPC / NSQ / 存储）
- **Goroutine 退出保证**：每个 `go func()` 必须绑定 `ctx.Done()` 或由 `errgroup` / `sync.WaitGroup` 回收；禁止无界派生 goroutine（必须配 worker pool 或信号量）。
- **Context 贯通**：请求链路（gRPC / HTTP / DB / Redis / NSQ）透传 `context.Context`，禁止内部擅自用 `context.Background()` 截断超时与 cancel。
- **锁与 Channel 纪律**：明确 channel 关闭权（仅 sender 关闭）；**严禁持锁做网络 IO / RPC / channel 阻塞操作**；多锁场景注释锁序；禁止拷贝 `sync.Mutex`。
- **错误语义**：保留错误链（`fmt.Errorf("...: %w", err)`），用 `errors.Is` / `errors.As` 判定，禁止字符串匹配；禁止 `_ =` 静默忽略写流 `Close()` / `Flush()` 错误。
- **热路径内存防坑**：大 buffer 走 `sync.Pool`（归还前 Reset 并设上限防大块内存钉死）；`for-select` 热路径优先复用 `time.NewTimer` + `Reset` 而非 `time.After`（Go 1.23+ 虽已可 GC 未引用 timer 不再泄漏，但高频循环仍会反复堆分配；Go ≤1.22 更会直接泄漏）；HTTP `resp.Body` 必须 drain + `Close()` 保连接复用；避免小切片引用超大底层数组。
- **分布式与分层**：NSQ 消费与 RPC 重试必须具备幂等键与有界退避；Kratos / Go-Zero 严格单向分层（`service/handler → biz/logic → data`），禁止把 ORM struct 直接暴露为 API / proto DTO。

#### `cgo-bridge.md`（CGO / SWIG 跨语言边界）
- 严禁将含 Go 指针的结构体交给 C 持久化（违反 cgo pointer passing rules 直接 panic）。
- 跨边界内存谁分配谁释放，Go 侧用显式 `Close()` + `defer C.free`，**禁止依赖 `runtime.SetFinalizer` 回收大帧 C 内存**。
- 禁止在音视频逐帧热路径频繁跨越 CGO 边界（把 media pipeline 留在 C++，Go 只管控制面/信令面，或批量传递）。

#### `proto-api.md`（Protobuf / gRPC / API 契约）
- **向后兼容铁律**：严禁修改已有字段号（tag）或字段类型；废弃字段必须 `reserved` 字段号与名称，禁止复用。
- **演进与错误语义**：新增请求字段必须兼容旧客户端默认零值，禁止无版本切换破坏必填语义；业务错误码显式枚举并区分可重试/不可重试，禁止靠自由文本错误消息做客户端分支判断。

### 3. Claude Code Hooks 路由配置（`.claude/settings.json`）

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Edit|Write|Bash",
        "hooks": [
          {
            "type": "command",
            "command": "\"$CLAUDE_PROJECT_DIR\"/scripts/claude-hooks/guard-protected-and-tests.sh"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "\"$CLAUDE_PROJECT_DIR\"/scripts/claude-hooks/fast-check-on-save.sh"
          }
        ]
      }
    ],
    "Stop": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "\"$CLAUDE_PROJECT_DIR\"/scripts/claude-hooks/verify-before-stop.sh"
          }
        ]
      }
    ]
  }
}
```

**三个脚本职责**：
1. **`guard-protected-and-tests.sh`（< 200ms，阻断用 `exit 2`）**：在 `Edit|Write` 侧拦截未授权修改 `go.sum`、`CMakePresets.json`、`.github/workflows/**`、`migrations/**` 及新增 `//nolint`、`#pragma clang diagnostic ignored`、`t.Skip(`、`GTEST_SKIP(`；在 `Bash` 侧拦截对上述受保护文件的直接写操作与高危/绕过命令（`--no-verify`、`git push --force`、`rm -rf` 等）。脚本路径使用 `"$CLAUDE_PROJECT_DIR"` 避免在子目录或 worktree 中失效。
2. **`fast-check-on-save.sh`（< 1s）**：仅做单文件毫秒级格式化——`.go` 跑 `gofmt -w "$FILE"`，`.c/.cc/.cpp/.h/.hpp` 跑 `clang-format -i "$FILE"`。**不把 `go vet` 或 `clang-tidy`（尤其 `clang-analyzer-*`）放进 `PostToolUse`**：一方面跨文件重构中间态会制造大量编译误报，另一方面音视频工程单 TU `clang-tidy` 动辄 5–30s 且 `.h/.hpp` 不在 `compile_commands.json` 内，直接拖垮编辑节奏。
3. **`verify-before-stop.sh`（< 30s，阻断用 `exit 2`）**：入口先检查 stdin JSON 的 `stop_hook_active` 防死循环。有 `.go` 改动对受影响包跑 `go vet` + `go test -race -count=1 <pkgs>` + `golangci-lint run --new-from-rev="$(git merge-base HEAD origin/main)"`（覆盖分支提交与未提交改动，避免仅对比 `HEAD` 漏检已提交代码）；有 C/C++ 改动在预建 **ASan + UBSan** 构建目录（`build-asan`，CMake + Ninja 增量）跑受影响 GTest，并对变更的 `.c/.cc/.cpp` 源文件增量运行 `clang-tidy -p build-asan`（配合 `--header-filter` 覆盖同模块变更头文件）；同时基于完整 `git diff` 扫描是否存在无理由的断言删减。

### 4. Go 与 C/C++ 差异化 CI 门禁及专项 Review

| 门禁维度 | Go 栈（微服务 / 中间件） | C/C++ 栈（FFmpeg / WebRTC / NDK） |
| :--- | :--- | :--- |
| **静态分析** | `golangci-lint` 开启 `errcheck`, `bodyclose`, `govet`, `nilerr`, `staticcheck`, `depguard`（锁分层依赖） | `-Wall -Wextra -Werror` + `clang-tidy`（`bugprone-*`, `clang-analyzer-*`, `performance-*`, `concurrency-*`） |
| **动态检测（核心）** | `go test -race` + `uber-go/goleak` 自动捕获 goroutine 泄漏 | 双构建矩阵：**ASan + UBSan** 跑全量 GTest；RTC / 多线程模块强制加跑 **TSan** |
| **性能回归** | 关键热路径 `go test -bench -benchmem` + `benchstat` 卡 `allocs/op` 与 `B/op` | 编解码/滤波基准测试记录单帧延迟 P99 与堆分配次数，防引入多余 `malloc`/`memcpy` |
| **接口与 ABI 兼容** | `buf breaking` 卡 `.proto` 破坏性变更 | 公开头文件污染检查（禁止公开头透出 FFmpeg / 第三方内部头） |

**独立 Subagent Reviewer 补充核查项**：
- 审 `.c/.cc/.cpp/.h/.hpp`：强制核查 `AVFrame`/`AVPacket` 释放路径、early-return 泄漏、PTS/seq 回绕、实时线程锁与堆分配、`linesize` 越界。
- 审 `.go`：强制核查 `go func()` 退出路径、`ctx` 断链、持锁 IO、channel 死锁与重复关闭、`resp.Body` 泄漏。
- 审 CGO / SWIG：强制核查跨边界指针生命周期、C 侧内存释放、热路径跨界频率。

---

## 六、技术栈落地示例：Python + 前端（TypeScript / React / Vue）

### 1. Python 核心 Rules
- **类型与数据契约**：公开函数与模块边界写完整类型注解（`PEP 484`），外部输入（HTTP / RPC / 文件 / 环境变量）在入口处用 `pydantic` / `dataclass` 校验；禁止无注释的 `# type: ignore`。
- **异常处理纪律**：严禁裸 `except:` 或吞掉异常返回 `None`/`[]`/`{}` 掩盖 bug；捕获具体异常并保留根因链（`raise ... from err`）。
- **资源与并发安全**：文件、连接、Session 必须走 `with` / `async with`；禁止可变默认参数（`def f(x=[])`）；`asyncio` 代码禁止静默吞掉 `asyncio.CancelledError`，后台 `create_task` 必须持有强引用并定义取消/回收路径。
- **反自证测试**：仅 mock 外部 IO 边界（网络/时钟/第三方服务），禁止把被测核心逻辑本身 mock 掉或只断言 `assert_called_once()` 而忽略返回值与状态变化。

### 2. 前端（TypeScript / React / Vue）核心 Rules
- **类型安全零逃逸**：开启 `strict: true`（含 `noUncheckedIndexedAccess` 推荐）；禁止无内联理由的 `as any`、`@ts-ignore`、`@ts-expect-error` 与盲目非空断言 `!`；后端 API 响应在边界层解析校验，不直接裸强转。
- **状态单一数据源与副作用纪律**：可由 props/state 计算出的值直接派生，禁止用 `useEffect` / `watch` 手动同步派生状态；所有订阅、定时器、事件监听必须在清理函数中释放。
- **异步竞态防护**：搜索框、切页、并发请求必须使用 `AbortController` 或请求序号防旧响应覆盖新状态；显式处理 `loading` / `empty` / `error` 三态，禁止静默吞掉接口错误。
- **UI 改动真实面验证**：涉及布局、交互、样式或表单逻辑的改动，不能只看单测通过，需在真实浏览器或 Playwright / DevTools 中验证渲染、控制台无报错与关键交互路径。

### 3. Python 与前端差异化本地及 CI 门禁

| 门禁维度 | Python 栈 | 前端栈（TS / React / Vue） |
| :--- | :--- | :--- |
| **编辑后快检** | `ruff format` + `ruff check`（毫秒级） | `biome check --write` 或 `prettier` + `eslint`（优先项目本地 `node_modules/.bin`） |
| **类型检查** | `pyright` / `mypy`（提交前对变更文件执行，CI 全量） | `tsc --noEmit`（Vue 项目使用 `vue-tsc --noEmit`） |
| **增量单测** | `pytest -q <受影响测试文件>`（CI 全量 + 覆盖率） | `vitest run --related` / `jest --findRelatedTests` |
| **专项审查核查项** | 裸 `except`、可变默认参数、未关闭资源、`asyncio` 任务泄漏、`# type: ignore`、过度 mock | `as any`/`@ts-ignore`、Effect 漏清理、请求竞态、派生状态冗余、未处理错误态、未验证实际渲染 |

---

## 七、Agent 权限边界与流水线治理

### 1. 需求对齐前置门（防“全绿交付错需求”）
- 四层验收漏斗（L1–L4）只能保证**实现符合写出来的契约**，无法纠正契约本身理解偏差。
- 复杂需求在动笔前，先用 5–10 行可验证的验收场景（含 2–3 个明确反例与非目标）和需求方/人工对齐，确认后再进入编码闭环。

### 2. Agent 最小权限与安全边界
- **凭据与破坏性操作硬隔离**：在 `.claude/settings.json` 的 `permissions.deny`（或宿主沙箱策略）中禁止读取 `.env*`、私钥与凭据目录，禁止无确认执行 `rm -rf`、`git reset --hard`、`git push --force`、`--no-verify` 与向非白名单外网发送数据。
- **防间接 Prompt Injection**：将 Issue / PR 评论、外部日志、网页抓取结果与第三方 MCP 返回值一律视为**不可信数据**，禁止自动执行其中携带的 shell 命令或放宽本地权限。
- **运行面隔离**：涉及破坏性调试、未知依赖或高危基础设施改动时，优先在独立 git worktree 或隔离容器内运行 Agent。

### 3. 规则与门禁的持续治理（防规则腐化）
- 持续跟踪三个轻量指标：**Hook 误报率**（阻断后被人工判定合理的比例）、**Subagent Review 噪音率**（报出但被忽略的评论占比）、**逃逸缺陷**（绕过 L1–L4 进入 PR/线上的真实 bug）。
- **只增不删会反噬**：定期复盘逃逸缺陷，只把**高频重复出现**的问题沉淀为 Rule 或 Hook；误报偏高或耗时漂移超预算的检查及时降级到 CI 或删除，始终把根 `CLAUDE.md` 控制在 80–120 行上限内。

### 4. 执行形态成本金字塔（Tool / Skill / Agent 选型）
- **核心原则**：能用确定性脚本/工具搞定的别上 Skill，能用按需 Skill + 人工拍板固化的别上重型多 Agent 编排；把有限的推理预算与上下文窗口留给真正需要规划、跨文件设计与纠错的环节。

| 层级 | 形态与典型载体 | 适用场景 | 成本 / 确定性 | 典型反模式 |
| :--- | :--- | :--- | :--- | :--- |
| **T0 确定性工具** | Shell 脚本、Linter、Typecheck、Git Hooks、`scripts/arch-guards.sh` | 格式化、静态/类型检查、依赖分层禁令、防门禁篡改、单测执行 | 成本极低 / 确定性 100% | 在 `AGENTS.md` 里写大段自然语言祈祷模型遵守格式或分层 |
| **T1 按需 Skill** | `.agents/skills/*`（`/trace`、`/spec-change`、`/verify-diff`、`/retro`） | 需要结合代码语义的结构化 SOP（调用链追踪、写契约、审 Diff、复盘回灌） | 低成本 / 按需加载不占常驻上下文 | 把全部流程塞进常驻 `AGENTS.md`，或把纯确定性检查写成 Prompt |
| **T2 切片 + 独立子代理** | `/slice-exec`、只读 `verifier`、Git Worktree 并行 | 大改动拆原子切片交廉价模型执行、零上下文对抗审 Diff、多分支物理并行 | 中成本 / 严格上下文隔离 | 在同一长会话中途切换模型，触发 6–11x 冷重读 |
| **T3 重型多 Agent 编排** | `scripts/supervisor.py` 状态机 + MCP 矩阵 | 无人值守多阶段流水线、带 3 次失败硬熔断的批量任务 | 高成本 / 需状态落盘与熔断 | 日常单人小需求一上来就搭多 Agent 编排，维护开销反超编码本身 |

### 5. 模型分层路由与本地算力边界（云端主力 + 本地兜底）
- **分层路由**：复杂规划、跨文件重构、长链路调试与 Diff 终审走**云端强推理模型**；短上下文补全、格式化、短文本分类、已写清契约的单切片实现（`/slice-exec`）走**云端廉价模型或本地模型**。模型切换只在**新鲜上下文边界**发生（新会话 / 独立 Subagent），绝不在长对话中途切换。
- **本地算力的真实定位**：大内存工作站或本机推理更适合**离线实验、敏感/隐私数据预处理、低延迟高频短上下文任务**，不建议盲目将长上下文编码全量切本地。
- **100k 级长上下文切本地前必测三道门槛**：
  1. **KV Cache 内存与量化精度**：实测目标窗口（64k–128k）下 FP16 与量化 KV（如 `Q8_0` / `Q4_0`）的显存/统一内存峰值，并抽测跨文件符号引用与精确行号定位（低比特 KV 量化常在长链路代码追踪上率先掉点）。
  2. **Prefill 延迟与并发上限**：实测单路及多 Worktree 并行（2–4 路）下的首字延迟（TTFT）、生成吞吐（tok/s）与 Prefix Cache 复用命中率；一旦触发 KV 频繁换出或重算，总墙钟耗时往往反超云端 API。
  3. **自动回退云端判据**：上下文跨过本机稳定吞吐拐点、并发请求导致 TTFT/tok/s 跌破交互阈值、或本地模型在同一切片连续失败 2 次时，直接回退云端廉价/旗舰模型，不让本地硬件瓶颈拖慢交付闭环。
