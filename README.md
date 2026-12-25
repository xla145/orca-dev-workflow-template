# Orca 研发工作流模板（`orca-dev-workflow-template`）

一套开箱即用的 **「单一长期主会话 Coordinator + Orca 原生编排（代码链路）+ 专职 Bot（环境链路）」** 混合研发交付模板，适用于单仓或多子仓项目。

## 架构全景

```text
你（研发主会话：唯一入口 & Coordinator）
   │
   ├── 1. 配置解耦
   │     ├─ 项目根 .env.project                → 基准分支、远端名、受保护环境分支（非敏感）
   │     └─ ~/.orca/secrets/<project>-test.env → 测试地址/账号/密码/验证码（仓库外，chmod 600）
   │
   ├── 2. 代码研发链路（Orca 原生编排：run-create / task-create / gate-create / worker-start）
   │     ├─ 技术分析 Worker（codex）           → 只读分析根因、方案、影响与测试建议
   │     ├─ 代码实现 Worker（codex）           → 从 origin/${PROJECT_BASE_BRANCH} 建隔离工作树实现自测
   │     └─ 代码审查 Worker（claude）          → 冻结目录独立复核，P0/P1 打回原实现 Worker（最多 3 轮）
   │
   ├── 3. 合并与门禁（严禁本地 git merge 直推目标分支）
   │     ├─ 推送功能分支 → 提 MR 到 dev（人工审批 + CI + 覆盖率门禁 → 平台侧合并）
   │     └─ DEV 业务验收通过后 → 提 MR 到 ${PROJECT_BASE_BRANCH} → 输出 TEST 交接清单
   │
   └── 4. 环境与外围链路（专职 Orca Bot，定向 handoff）
         ├─ 部署 Bot（CI/Jenkins）             → 仅执行过门禁后的 DEV 构建/部署/健康检查
         ├─ 测试 Bot（agent-browser）          → 读取本机 600 权限安全配置跑冒烟/回归，结束后关会话
         └─ 日志 Bot                           → 限定环境/服务/实例/版本/时间窗/租户的脱敏排障
```

## 5 条核心铁律

1. **一入口一真相**：所有任务只在研发主会话发话；执行中以 Orca Run/Worker 为实时真相，`workspace/tasks/` 只做归档、断点与资源锁登记（只读任务不落盘）。
2. **基线配置化 + 隔离开发**：新功能与修 Bug 统一从 `.env.project` 的 `origin/${PROJECT_BASE_BRANCH}` 切出分支与隔离工作树（`target/<任务ID>/<子仓名>`），主工作树只读，一目录唯一写入者。
3. **合并必走 MR**：合入 `dev`/基准分支/`test`/`prod` 一律提 MR 走平台审批与门禁，禁止本地 `git merge` 直推；严禁从环境分支反向合入其他分支。
4. **凭据不入消息**：派单只传 `环境 + URL + 角色键名 + 安全文件路径`，运行时读取、严禁在聊天/日志/报告中回显。
5. **授权到点即停**：开发默认停在审查；构建成功、HTTP 200 或测试 Bot 回报均不等于业务验收通过，需人工显式确认后才解锁合入基准分支。

## 目录结构

- `scripts/init-project.sh`：一键将模板初始化到目标项目目录，自动替换项目名与基准分支并生成本机 `600` 权限测试配置模板。
- `template/`：可直接复制到新项目根目录的完整骨架（`AGENTS.md`、`.env.project`、`.agents/skills/`、`workspace/tasks/`）。
- `bots/`：精简 4 段式专职 Bot `SOUL.md` 模板（仅部署/测试/日志三类外围 Bot；代码链路直接用 Orca 原生 Worker）。
- `secrets/project-test.env.example`：本机测试环境与账号配置模板。

## 5 步快速应用到新项目

### 1. 一键初始化骨架

```sh
./scripts/init-project.sh \
  --target /path/to/your-project \
  --project-name "我的项目" \
  --project-slug my-project \
  --base-branch main
```

（也可以手动将 `template/` 下的文件复制到新项目根目录并替换占位符。）

### 2. 补充项目专属信息（3 处）

1. 编辑目标项目根目录 `.env.project`：确认基准分支 `PROJECT_BASE_BRANCH`、远端名和受保护环境分支；
2. 编辑 `.agents/skills/dev-release/SKILL.md`：填好你的仓库与 CI/Jenkins 任务映射表；
3. 编辑 `.agents/skills/code-review/SKILL.md`：按技术栈挂载对应专项清单（Java / Go / Python / 前端）。

### 3. 填写本机测试凭据（仓库外）

编辑脚本生成的 `~/.orca/secrets/<project-slug>-test.env`（已自动设置 `chmod 600`），填入 DEV/TEST 服务地址、测试账号与验证码，绝不提交到 Git。

### 4. 配置外围专职 Bot（可选）

- **代码链路无需建任何 Bot**，直接用 Orca 原生 `worker-start`（`codex` + `claude`）。
- 如需 DEV 部署、系统测试、日志排查 Bot，参考 `bots/*.SOUL.md` 创建或复用本机对应 Bot 的 `SOUL.md`。

### 5. 跑一次 1 分钟只读演练

在新项目的研发主会话发送：

> 按规则用 Orca 编排跑一次只读核对演练，验证 Run / Task / Worker 回报和资源锁，不改业务代码。

验证通过后即可直接用于真实需求交付。
