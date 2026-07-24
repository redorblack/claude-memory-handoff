# claude-memory-handoff

> 基于 Claude Code 原生 memory 的**跨会话 / 跨 compact 连续性**插件。

[English](./README.md) · **简体中文**

---

## 是什么

长任务会跨越不止一个会话、也不止一次 compact。Claude Code 有原生的按项目 memory 目录,但没人替你往里写、也没人替你读回来。`claude-memory-handoff` 就是**四个小 hook**,只干这一件事:

```
        ┌─ PostToolUse ──────────── session-observe.sh  → /tmp/claude-obs-<sid>.jsonl
        │                                                   (轻量活动日志)
        │
    本   ├─ PreCompact ────────────── pre-compact.sh     → memory/.compact-checkpoint.md
   会话  │                                                   (熬过 compact)
        │
        └─ Stop ───────────────────── session-end.sh    → memory/.session-<日期>.md
                                                            + MEMORY.md 索引

    下   ── SessionStart ───────────── session-start.sh  ← 读取最新鲜的:
   会话                                                     1. compact checkpoint (≤48h)
                                                           2. 上次会话摘要 (≤3d)
                                                           3. WIP handoff (≤14d)
                                                    → 作为恢复上下文注入
```

设计**刻意保持最小**:只记录"发生了什么"并在下次浮出。它**不**给你的工作打分、不学习你的习惯、也不写任何知识库(scope 保证见 [`SECURITY.md`](./SECURITY.md))。

## 三个恢复信号

`session-start.sh` 最多注入三段一行上下文,每段都有新鲜度门,过期的绝不带进新会话:

| 段 | 来源 | 新鲜度 | 含义 |
|---|---|---|---|
| `recovery:` | `.compact-checkpoint.md` | ≤ 48h | 你刚 compact 过 —— 这是当时的位置 |
| `prev-session:` | 最新 `.session-<日期>.md` | ≤ 3 天 | 上次会话动了什么 |
| `focus:` | `project_wip_handoff.md` | ≤ 14 天 | 你明确交接给自己的任务 |

## 安装

标准 Claude Code 插件:

```bash
git clone https://github.com/redorblack/claude-memory-handoff.git
```

让 Claude Code 指向克隆目录(含 `.claude-plugin/plugin.json` 和 `hooks/`),或把 `hooks/*.sh` 拷到你自己的 hooks 旁边。

## 启用(opt-in,默认关闭)

这些 hook **会写文件**(这正是它的价值),所以不 opt-in 就什么都不做:

```bash
cp hooks/hooks.json.example hooks/hooks.json
```

**先读 [`SECURITY.md`](./SECURITY.md)。** 它列出每个 hook 读什么、写什么。一句话:全部本地,只在 `$HOME/.claude` 和 `/tmp` 下;无网络、无 telemetry、不执行你的输入。

## 写 handoff(唯一需要手动的部分)

`session-start.sh` 会**读** `project_wip_handoff.md`,但**没有 hook 会写它**—— handoff 是人的判断("明天我想跟自己说什么"),不该自动生成。任务做到一半停下时自己写。随包的规则 [`references/memory-discipline.md`](./references/memory-discipline.md) 给了触发时机和模板,路径是 `<你的项目 memory 目录>/project_wip_handoff.md`(任务完成后删掉)。

> **已知缺口 / 适合首个 PR:** 一个 scoped、opt-in 的 `project_wip_handoff.md` 写入器。见 `CONTRIBUTING.md`。

## 安全与安全发布

从私有工作流蒸馏而来,自带脱敏门:

```bash
scripts/sanitize-check.sh     # exit 0 = 干净,exit 3 = 别发布
```

公司专有词放进 `scripts/.denylist`(git-ignored;拷 `scripts/denylist.example`)。

## License

[MIT](./LICENSE)
