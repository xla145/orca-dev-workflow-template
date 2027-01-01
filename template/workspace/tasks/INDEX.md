# {{PROJECT_NAME}} 任务总览

使用方法见 [研发主会话使用手册](USAGE.md)。

## 任务看板

| 任务 | 外部单号 | 状态 | 执行者 | 依赖或等待条件 | 下一步 |
|---|---|---|---|---|---|

## Coordinator 操作

- 编号规则：优先复用需求号；无需求号时按 `TASK-YYYYMMDD-NNN` 递增建档到 `active/`。只读请求不建文件。
- 阶段切换、遇阻和收工时先更新任务详情，再同步本看板；任务完成后移入 `completed/`，暂停任务移入 `paused/`。
- 实时执行状态以 Orca Run/Worker 为准；工作树快照见 [WORKTREES.md](WORKTREES.md)。
