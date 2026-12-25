---
name: base-merge
description: DEV 业务验收通过后，将已验证的功能提交通过 MR 合入项目基准分支（PROJECT_BASE_BRANCH），生成供他人部署 TEST 的交接清单。不执行环境发布。
---

# DEV 验收后合入基准分支

遵循[工作区约定](../../../AGENTS.md)、[研发流程](../project-delivery/SKILL.md)和[统一代码审查](../code-review/SKILL.md)。目标基准分支从进程环境变量或项目根 [`.env.project`](../../../.env.project) 的 `PROJECT_BASE_BRANCH` 读取（缺失或落入 `dev`/`test`/`prod` 时立即停止确认）。唯一合入目标为该基准分支，不修改 `dev`、`test`、`prod`，不执行 SQL，不触发 TEST 部署。

## 先确认验收，再发起 MR

1. 仅在用户明确确认本次需求 DEV 业务验收通过后才进入本流程。构建成功、健康检查通过或“等我测完”均不算业务验收确认。
2. 从 DEV 发布记录还原本次涉及的每个仓库、功能分支、已验收功能 SHA、DEV 实际构建 SHA 与验收范围。
3. 逐仓运行 `git worktree list --porcelain`、`git status -sb`、`git fetch origin`，核对功能提交确已进入已验收的 DEV 构建。
4. 来源严格限定为已验收的功能提交，**严禁从 `dev`、`test`、`prod` 反向合入或重建补丁**。

## 逐仓核对与提交 MR

```sh
git log --oneline --parents "origin/${PROJECT_BASE_BRANCH:?}..${feature_sha:?}"
git log --merges --oneline "origin/${PROJECT_BASE_BRANCH:?}..${feature_sha:?}"
git diff --stat "origin/${PROJECT_BASE_BRANCH:?}...${feature_sha:?}"
git diff --check "origin/${PROJECT_BASE_BRANCH:?}...${feature_sha:?}"
```

- 对最终差异核对测试、统一审查与[MR 门禁](../code-review/references/mr-gate-checklist.md)。
- **严禁本地 `git merge` 直推 `origin/${PROJECT_BASE_BRANCH}`**；必须推送已验收功能分支并创建/复用指向基准分支的 MR，确认 MR 来源与已验收版本一致。
- 审批、CI 或覆盖率门禁未齐时停在 MR 待审批阶段，提供 MR 链接与缺口。
- 平台侧 MR 合并完成后刷新远端，核验 `git merge-base --is-ancestor "$feature_sha" "origin/$PROJECT_BASE_BRANCH"`（压缩合并按 MR 复核）并记录最终完整 SHA。

## 输出 TEST 部署交接清单

全部关联仓库核验完成后，在当前对话输出可复制的 TEST 部署交接清单：仓库、服务、基准分支完整 SHA、MR 链接、DEV 验收范围、测试结果、必要配置/数据库脚本顺序、回退参考和待验证项，并标明“TEST 尚未部署，由部署同事执行”。
