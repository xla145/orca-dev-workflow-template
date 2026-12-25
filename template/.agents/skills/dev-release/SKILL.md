---
name: dev-release
description: 项目 DEV 发布流程。用于用户明确要求将本次改动提交、通过 MR 合入 dev 并调用部署 Bot 发布，或续办该流程。仅讨论方案或查状态时保持只读，不触发发布。
---

# DEV 发布流程

遵循[工作区约定](../../../AGENTS.md)和[研发流程](../project-delivery/SKILL.md)。主会话负责版本核对、发布 Gate 和 MR 管理；部署 Bot 只负责主会话交接后的 DEV 构建、部署和健康检查。

## 服务与 CI 任务映射（按项目修改）

| 仓库 | 影响范围 | DEV CI/Jenkins 任务（执行前核实） |
|---|---|---|
| `<repo-frontend>` | 前端服务 | `dev.example-frontend` |
| `<repo-backend>` | 后端服务 | `dev.example-backend` |

## 提交和合并（一律走 MR）

1. 逐仓核对工作树、当前分支、暂存区与远端进度；执行 `git fetch origin`，保留其他任务改动。禁止将 `dev`、`test`、`prod` 直接或间接合入其他分支。
2. 按改动范围自测并执行[统一代码审查](../code-review/SKILL.md)，仅暂存本次文件后提交并推送功能分支。
3. **一律通过提交 MR（Merge Request）将本次功能分支合入 `dev`**，保持远端基准分支（按 [`.env.project`](../../../.env.project) 中 `PROJECT_BASE_BRANCH` 读取）不变，**严禁在本地执行 `git merge` 后直推 `origin/dev` 或远端基准分支**。登记功能分支、验收提交和后续基准目标分支。
4. 每次提交或合并 MR 前核验来源、实际差异及[MR 门禁](../code-review/references/mr-gate-checklist.md)。审批、测试或覆盖率门禁缺失时停在 MR 待核实阶段，列出 MR 链接与缺口。待平台门禁与审批通过后由平台侧完成合并。
5. 逐仓用 `git merge-base --is-ancestor <功能提交> origin/dev`（压缩合并按 MR 映射）核对可达性与实际内容，记录 `git rev-parse origin/dev` 完整 SHA。全部关联仓库核实通过后才进入发布。

## 发布和验收

- 检查当前部署、队列与在途构建。按[Bot 任务消息](../project-delivery/SKILL.md#bot-任务消息)定向交接给部署 Bot，列出功能 SHA、完整 `dev` SHA、目标服务、CI 任务、依赖顺序与健康检查要求。
- 核对实际检出 SHA、构建号、部署状态和服务健康检查；失败先定位失败阶段并按需派日志 Bot 补证，禁止盲目重发。
- 目标版本就绪后，按授权委托测试 Bot 执行关键业务冒烟：只传实际版本、服务地址、角色键名、本机安全配置路径（默认 `~/.orca/secrets/{{PROJECT_SLUG}}-test.env`，不传明文密码）、用例与数据/扣费边界。首页 HTTP 200 不代表业务通过。
- 保留功能分支、完整功能 SHA、DEV 实际构建 SHA 和验收范围；用户明确确认 DEV 业务验收通过后，转入[验收后合并](../base-merge/SKILL.md)。
