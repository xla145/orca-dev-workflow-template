# {{PROJECT_NAME}} 开发约定

适用于本工作区开发任务；修改子仓时同时遵循该仓已有规范。完整执行手册见[研发流程 Skill](.agents/skills/project-delivery/SKILL.md)。

## 1. 快慢双车道（保底线、砍仪式）

开工先做**真伪与复现预检**，确认是真问题后亮 **3 行调度卡**（`车道 / 一句话理由与来源 / 拟启动角色`），再按复杂度分流：

- **快车道（单仓小 Bug / 小需求：改动 ≤8 文件且无高风险）**：
  - **不建 Run / Task / Gate、不写长 spec、不冷启动独立审查 Worker 或强制本机起服跑测试 Bot**（主控与编码跨厂商直审，0 冷启动）；
  - 优先复用常驻 `target/small/<子仓>` 工作树从最新 `origin/${PROJECT_BASE_BRANCH}` 切 `small/<任务ID>` 短分支，直接定位、修改、`deslop` 自清、跑精准单测 + 1 秒棘轮脚本 `diff-ratchet.sh`，并按[统一审查](.agents/skills/code-review/SKILL.md)做 Diff-Only + 1 跳影响面自审；
  - 自审通过后先同步最新 `origin/${PROJECT_BASE_BRANCH}`，再推功能分支、提并合并 `dev` MR、核验 `origin/dev` SHA 后派 `部署 Bot` 发 DEV 并健康检查，等待「DEV 验收通过」；仅在 `workspace/tasks/INDEX.md` 记 1 行进度（含外部单号列）。
- **标准车道（跨仓、核心状态机/编排、大需求或高风险变更）**：
  - 走 Orca 编排与专职 Worker：`技术分析`（`codex`，只读，必输出「修改影响范围 + 5 步端到端闭环 + 小切面拆分」，等人工拍板方案）→ 隔离工作树 `代码实现`（`codex`）→ 先加载 `.env.project` 以 DEV 配置本地起服 + `测试 Bot`（新任务首测 `--chat new`，同任务 QA1～QA3 复用原对话、超 3 轮换新）实测留截图 → 1 秒棘轮 → `代码审查`（`claude`，Diff-Only，主控逐条 `Accept/Drop` 裁决；1～2 处小修由主控直验 Diff 收口免开 R2，大返工最多 1 轮）；
  - 常规非高风险且 `P0=0 & P1=0` 后自动合 `dev` MR、派 `部署 Bot` 发 DEV 并通知验收；高风险、需求歧义、1 轮返修未过或阻塞时立即停在待人工审核并提醒。
- **高风险定义**（强制进标准车道 + 人工审核）：SQL/库表迁移、权限/资金/租户隔离核心逻辑、破坏性公共接口变更。
- **外围专职 Bot**：`上游收集 Bot`（零 Token `--precheck` 预检；有变化时直接 `orca agent launch` 新开干净总控会话，基准合入后按单号回写）、`部署 Bot`（仅 DEV，单次阻塞脚本禁 `sleep`）、`测试 Bot`（同任务 QA1～QA3 复用原对话、批处理+精简快照、结束必关浏览器会话）、`日志 Bot`（单次查询脚本强制环境 `namespace` 隔离与脱敏）。未获授权不自动启动 Worker/Bot。

## 2. 不可违反的 5 条硬红线

1. **基准分支红线**：任何情况下**严禁自动合入基准分支**（从根 [`.env.project`](.env.project) 读取 `PROJECT_BASE_BRANCH`，当前 `{{BASE_BRANCH}}`），必须等用户明确回复「DEV 验收通过」后才按[验收后合并](.agents/skills/base-merge/SKILL.md)合入、回写外部单状态、输出 TEST 交接清单并安全回收本任务干净工作树。
2. **合并必走 MR、合 `dev` 前必先同步基准分支、禁环境分支倒流**：先 `git fetch origin` 从 `origin/${PROJECT_BASE_BRANCH}` 切分支；**提/合并 `dev` MR 前，必须先将最新 `origin/${PROJECT_BASE_BRANCH}` 合入当前功能分支并解决冲突、复测通过后再推送**（由 `diff-ratchet.sh` 自动拦截）；合入 `dev` / 基准分支 / `test` / `prod` **严禁本地 `git merge` 直推**，必须走平台 MR；严禁将 `dev`/`test`/`prod` 合入其他分支。
3. **数据访问与安全红线**：凭据/密钥仅走安全配置，严禁入源码、日志或截图；后端若为 Java/MyBatis 栈，严禁新增 JDBC 直连（`JdbcTemplate`/`Connection`/`PreparedStatement` 等）或手写拼接 SQL，自定义 SQL 统一放 `*Mapper.xml` 参数化绑定（`#{}`）。
4. **先复现再修、防回归与基线旧债隔离**：**拿到 Bug 必须先在最新基准代码或对应环境实测/单测复现，确认问题确实存在再动代码（已合入基准或无法复现时严禁强行修改，直接附证据回报）**；遵循**先删死代码再加新代码、迁移调用方后同批删旧 API（不留兼容壳）**，交活前 `deslop` 自清（清复述“做什么”的废话注释只留“为什么”、无根据防御、`as any`）；**普通改动只跑直接对应的定向测试，命中高耦合枢纽文件时加跑最小回归测试包并做「修 A 保 B」成对验证**，严禁跑全仓测试套件；**基线已有旧测试失败只用 1 行说明，绝不卡当前任务**。
5. **降耗、共享记忆与起服规矩**：修改核心模块前按需扫一眼 [`workspace/memory/LESSONS.md`](workspace/memory/LESSONS.md) 对应小节避坑；查调用链/大文件（>500 行）优先用 `codegraph_explore` 或 `grep -n` 按 ±80 行读写，严禁整文件通读；派发 Bot/Worker 后直接结束本轮等自动唤醒，严禁用模型 `sleep` 轮询；本地起服前先加载项目 `.env.project`（仅连 DEV 配置，严禁连 TEST/生产），用完停服释放端口。
