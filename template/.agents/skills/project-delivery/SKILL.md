---
name: project-delivery
description: 项目主会话协调与混合编排研发流程，涵盖任务拆分、Orca 原生编排（Run/Task/Gate/Worker）、专职 Bot 调度、依赖与资源锁、工作树管理、代码审查与复审、发布验证和续办。
---

# 项目研发流程

先核对[项目约定](../../../AGENTS.md)、[任务看板](../../../workspace/tasks/INDEX.md)和涉及的子仓规范。讨论流程、询问部署方法或引用指令不触发实际操作。

## 多任务协调

1. **先转译再建 Run 与定范围。** 收到用户口语需求后，主会话（Coordinator）先执行全局前置转译，将其整理为紧凑、无歧义的结构化 AI 指令（目标、涉及仓库与边界、可验证验收标准、禁止项、授权终点与回报字段）；意图清晰直接派发，缺关键前提或有歧义时先向用户简短确认。严禁将未经整理的口语原话直接转发给 Worker 或 Bot。主会话只调度本次获授权的任务。多步骤或并行任务通过 `orca orchestration run-create --environment local --objective "<目标>"` 建立 Run，并用 `task-create` 拆出子任务及依赖（`--deps`）。需要落盘归档的开发/交付任务按[模板](../../../workspace/tasks/TEMPLATE.md)记录 Run/Task/Gate ID 与工作树映射；只读请求沿用对话记录，不创建台账文件。
2. **挂 Gate 与选任务。** 需要用户确认方案、审查放行或发布审批的节点，用 `gate-create --task <task_id>` 挂原生决策门禁；未 `gate-resolve` 前不放行下游。每次被唤醒时执行 `task-list --environment local --ready --brief` 选取就绪任务。已授权并行时对互不冲突的就绪任务并发启动 Worker（单批不超过 4 个），否则串行。
3. **核对并登记占用。** 派发前查 `orca orchestration worker-list --environment local --json`、原会话、在途进程、工作树真实路径与共享链接、分支、端口、数据库数据范围、缓存、CI/Jenkins 队列和环境。独立工作树可并发，重叠写入、共享构建输出或测试数据冲突时排队。合并、共享环境发布至验收共用一个串行队列，等待审批期间不预占。
4. **分渠道派发。** 按[执行角色和编排边界](../../../AGENTS.md#执行角色和编排边界)区分渠道：代码链路（分析 / 实现 / 审查）走「Orca 编排调度」启动受监管 Worker；环境与外围链路（部署 / 测试 / 查日志）走「Bot 任务消息」。收到任务的 Worker 和 Bot 仅执行指定阶段并回报主会话，不写共享台账、不转派、不改变授权。
5. **收回结果。** 阶段切换、遇阻、结束时回报任务及尝试编号、会话/Dispatch、路径、完整 HEAD、差异摘要、测试证据、在途操作、阻塞、未验证项和下一步（不适用项说明原因）。主会话只接收匹配当前尝试与版本的结果，按实际证据验收后解锁后继任务或解除 Gate。
6. **异常、暂停与恢复。** 收到 `escalation` 时：`lost` 先执行 `worker-show` 核实存活，`unverifiable` 不得直接重派，须报告不确定性；`exited` 确认进程退出后决定重试或报告用户。主动暂停或取消时先 `worker-stop` 围栏停机，确认写入、构建停止后再释放资源锁。恢复前重新核对授权、版本、资源与 `worker-list`，禁止重复派发。

### Orca 编排调度

- 研发 Worker 统一使用 `--worktree current` 启动（确保可读根 `AGENTS.md` 与 `.agents/skills/`），由主会话按「Git 工作树管理」在 `target/<任务标识>/<子仓名>` 预建并回收隔离工作树。
- 将完整任务说明写入临时 spec 文件，通过 `orca orchestration worker-start --environment local --task <task_id> --worktree current --agent <codex|claude> --spec-file <path> --json` 启动（分析与实现默认 `codex`，独立代码审查默认 `claude`）。**降耗分流**：复现清晰的单仓小 Bug 跳过单独的 `技术分析 Worker`，直接由 1 个 `代码实现 Worker` 在隔离工作树内一步完成「定位 + 修复 + 针对性自测」；多模块/复杂新需求先只读分析出方案（**必含「修改影响范围」**：拟改动清单、1 跳共享调用方跨业务影响、明确不动范围与防回归验证项），经用户确认后再开编码，杜绝方案未定多轮返工。spec 须写清父/子任务 ID、唯一尝试编号、授权终点、根约定与 Skill 路径、仓库、唯一允许操作的工作树路径、分支、完整基线 SHA、允许与禁止操作、资源锁避让项、验收标准和回报字段。
- 监管与续跑：执行中用 `worker-show` / `worker-read` 查进度；Worker 发起 `ask` 时按授权用 `orchestration reply` 答复或先请示用户；审查发现真 P0/P1 需返修时，**必须复用原实现会话**（`orchestration send --to dispatch:<实现dispatch_id>`，新尝试编号，最多 1 轮）以复用上下文缓存，严禁为返修另起新实现 Worker；复审同样**复用原审查会话且只核验本次修复增量 diff**，禁止对未改动代码再发掘新 P1。P2 一律不触发返修。
- `worker_done` 仅代表该任务结束，不代表门禁或业务验收通过。

### Bot 任务消息

- 主会话核对 `orca bot list --json` 中的名称、唯一身份、职责、暂停状态和已有会话。只定向到授权专职 Bot，不投群组，不经其他 Bot 二次转派。
- 不同任务分开会话：新任务用 `orca orchestration send --to bot:<名称> --chat new --type handoff`（咨询用 `--type question`），长正文用 `--body-file`。续办定位原 `--chat <id>`。
- 派发正文包含父/子任务 ID、唯一尝试编号、目标、用户授权终点、根约定和相关 Skill 路径、服务/环境、目标 SHA、允许和禁止操作、资源边界、验收标准和回报要求。只发必要的脱敏信息，**严禁传明文密码/验证码/Token**。
- 回执只证明投递，收到开工/完成证据才推进状态。超时或结果不明时查询原会话，不另开会话重复派发。

### 任务 Gate

1. **范围与方案**：核实需求、验收、授权、涉及仓库和工作树。
2. **代码 Gate**：差异、测试、统一审查、来源和 P0/P1 结论齐全。
3. **发布 Gate**：人工审批、覆盖率、MR、实际 SHA、构建和环境明确。
4. **业务 Gate**：部署版本、健康检查、业务步骤、失败项和未验证范围齐全。

## Git 工作树管理

- **先盘点工作树。** 在涉及的每个仓库执行 `git worktree list --porcelain`，核实绝对路径、分支、HEAD、已有改动和在用会话。分析、只读审查、查日志及验收默认不创建工作树。
- **新开发默认隔离，基线从 `.env.project` 读取。** 所有新增功能与修复 Bug，先读取 `PROJECT_BASE_BRANCH`（见根目录 [`.env.project`](../../../.env.project)；缺失或落入 `dev`/`test`/`prod` 时立即停止并确认），逐仓执行 `git fetch origin`，以最新 `origin/${PROJECT_BASE_BRANCH}` 创建分支与隔离工作树（`git -C "$repo" worktree add -b "$branch" "$path" "origin/$PROJECT_BASE_BRANCH"`），放在 `target/<任务标识>/<子仓名>` 下。严禁从 `dev`、`test`、`prod` 切分支。
- **复用与冻结。** 开发、自测、修复和复审沿用同一目录；审查时冻结写入，只读核对同一份差异。
- **结束时安全回收。** 用 `git -C "$path" status --porcelain=v1 --untracked-files=all --ignored` 核对无未提交改动、无独有提交、无活跃进程占用后，再用 `git -C "$repo" worktree remove "$path"` 精确回收，不自动强制删除或删除分支。

## 代码审查与复审

1. **涉及 UI 的 Bug 修复与功能开发先用 DEV 配置起服实测并截图留证**：若变更涉及前端页面、交互或视觉表现，须在隔离工作树核对并登记空闲端口后，**默认使用 DEV 配置信息**（`dev` Profile、前端 DEV 代理及 `DEV_*` 测试凭据，严禁连 TEST 或生产）启动本地服务，由主会话派单给测试 Bot（传本地地址、`DEV_*` 角色键名、本机安全配置路径、证据截图目录 `outputs/qa/<任务ID>/<尝试编号>/` 及验收项）使用 `agent-browser` 完成真实 UI 验证，**留存通过/失败关键截图与逐项通过结果**，结束后停止本次临时服务并释放端口；禁止仅用构建或单测代替 UI 实测。
2. 单独 Review、开发自测结束、提交、合并或处理冲突前，执行[统一代码审查](../code-review/SKILL.md)。来源违规或无法核实立即停止。
3. 审查时只读检查，报告实际版本、所用清单、P0/P1/P2 数量、问题位置、触发条件、影响、建议、实测结果、未核实项及提交/合并结论。
4. 初审不计轮次。自动修复、复测与增量复审合计 1 轮，**同一需求最多自动修复 1 轮**（即最多「初审 + 1 次增量复审」）；P2 一律不触发返修。1 轮后仍有真 P0/P1 则立即停止并转交人工审核。阻断未解除不得提交、合并或发布。
