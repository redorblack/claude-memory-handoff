# claude-memory-handoff

> 基于 Claude Code 原生 memory 的**跨会话 / 跨 compact 连续性**插件。

[English](./README.md) · **简体中文**

---

## 是什么

长任务会跨越不止一个会话、也不止一次 compact。Claude Code 有原生的按项目 memory 目录,但没人替你往里写、也没人替你读回来。`claude-memory-handoff` 就是**四个连续性 hook**(外加一个可选的 handoff nudge),只干这一件事:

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

## ✨ 亮点

- **新鲜度门恢复(48h / 3d / 14d)** —— 每个信号按各自时钟衰减,陈旧上下文绝不漏进新会话误导你。这是防"记忆污染"的设计。
- **熬过有损压缩的 checkpoint** —— `PreCompact` 在摘要把细节丢掉*之前*落一份结构化记录,`SessionStart` 再读回。
- **零依赖纯 markdown** —— 无 SQLite / 向量库 / worker / 端口 / 网络,整个"数据库"就是几个能 `git diff`、grep、手改的 `.md`。
- **机器记机械 + 你写判断** —— hook 自动写分支 / 脏文件 / 会话摘要,handoff 留给你写,nudge 只在收工时提醒,绝不代写。

## 🚀 快速开始

1. **克隆并接入** —— `git clone` 后让 Claude Code 指向该目录(含 `.claude-plugin/plugin.json` 和 `hooks/`)。
2. **启用(opt-in)** —— `cp hooks/hooks.json.example hooks/hooks.json`。hook 会写文件,不 opt-in 就什么都不做。先读 [`SECURITY.md`](./SECURITY.md)。
3. **正常干活** —— 每次工具调用 / compact / 会话结束时,hook 自动写活动日志、compact checkpoint、会话摘要 + `MEMORY.md` 索引。
4. **收工写 handoff** —— 说"收工 / 下班 / 明天继续",`handoff-nudge` 提醒你在 `project_wip_handoff.md` 留一句"明天想跟自己说什么"(你写,绝不代写)。
5. **下次自动恢复** —— 下个会话 `SessionStart` 按新鲜度门注入 `recovery:` / `prev-session:` / `focus:` 上下文。
6. **发布前脱敏** —— 推送到公开仓库前跑 `scripts/sanitize-check.sh`(exit 3 = 别发布)。

> 详见下面的「安装」「启用」「写 handoff」小节。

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

## 写 handoff(人在环内的部分)

`session-start.sh` 会**读** `project_wip_handoff.md`,但**没有 hook 会写它**—— handoff 是人的判断("明天我想跟自己说什么"),不该自动生成。可选的 **`handoff-nudge`** hook 做的是在对的时机*提醒*你:当你的话像是要收工(收工 / 下班 / 明天继续)时,它提醒你写 handoff;像是要开工(继续 / 开工 / 接着做)时,它提醒模型先恢复上下文。内容仍由你来写。随包规则 [`references/memory-discipline.md`](./references/memory-discipline.md) 给了双向触发词和模板,路径 `<你的项目 memory 目录>/project_wip_handoff.md`(完成后删掉)。

> **已知缺口 / 适合首个 PR:** nudge 只负责提醒,仍缺一个 scoped 的 `project_wip_handoff.md` *自动写入器*。见 `CONTRIBUTING.md`。

## 横向对比 How it compares

跨会话连续性是 Claude Code 社区呼声最高的需求之一,所以这是**红海不是空白**。市面有两条主流路线,且都收敛到「本地 markdown + 生命周期 hooks」:

- **自动记忆流** —— 如 [claude-mem](https://github.com/thedotmack/claude-mem):hooks 全自动 capture / compress / inject,底层本地 SQLite(可选向量库)。
- **显式 handoff 流** —— 如 [Superpowers](https://github.com/obra/superpowers)、[thepushkarp/handoff](https://github.com/thepushkarp/handoff)、[claude-handoff](https://github.com/REMvisual/claude-handoff):用 slash/skill 命令写一份你掌控的结构化 handoff markdown。

本插件**夹在两者之间**—— hook 自动写机械记录,handoff 保留为人工的刻意笔记。一眼对比:

| 相比 | 你得到 | 你放弃 |
|---|---|---|
| **claude-mem**(自动 / SQLite) | 可读、可 grep、可 `git diff` 的纯 markdown;无 DB、无常驻 worker、不占端口、无网络 | 语义检索、自动摘要压缩 |
| **handoff 插件群**(手动) | 自动的 PreCompact checkpoint + session summary + 收工/开工 nudge | 全自动的 handoff 写入器(仍是你的 30 秒) |

### 设计取舍:为什么是 handoff,而不是更聪明的自动摘要

自动摘要能告诉你*哪些文件改了*,但**说不出**你当时卡在哪、已经定了什么、下一步想干嘛 —— 那些只在你脑子里,却是跨越一次中断时最该带走的东西。去追一个越来越聪明的机器摘要,是在追一个永远差一口气的目标。

所以本插件按"谁更擅长"分工:

- **机器记机械的** —— 分支、脏文件、改过的文件、compact 前的 checkpoint。全自动、经 hook、零成本。
- **你记判断的** —— handoff。nudge 只在你收工那一刻拍你肩膀("30 秒:还剩什么、坑在哪?"),**绝不代写** —— 因为一份*假装*的判断比没有更糟。

这就是全部主张:**别把值得思考的那部分自动化掉。**

### 独特设计

- **新鲜度门恢复(48h / 3d / 14d)** —— 别家很少费心做的一招。它*不*把全部记忆倒进新会话,每个信号按各自的时钟衰减:compact checkpoint 约 48h 内有意义、session summary 3 天、handoff 14 天 —— 于是**陈旧上下文绝不会漏进来误导你**。这是防"记忆污染"的设计。
- **熬过有损压缩的 checkpoint** —— `PreCompact` 在 Claude Code 的摘要把细节丢掉*之前*落一份结构化记录(分支 + 脏文件),`SessionStart` 再读回。
- **零依赖纯 markdown** —— 无 SQLite、无向量库、无 worker、不占端口、无网络。整个"数据库"就是几个能 `git diff`、grep、手改的 `.md`。
- **CJK 感知的 compact 时机** —— compact 引导把 CJK/English token 比例算进去(CJK token 效率低得多,应更早压缩)。对非英文工作流的一点体贴。

### 哪里更弱(实话)

- **没有语义检索。** 召回靠 grep + 新鲜度门,不是向量/全文检索。要"找三周前那个东西",claude-mem 赢。
- **session summary 很浅。** 只记*哪些*文件被动过,不记*改了什么*的语义 diff —— 是面包屑,不是 changelog。
- **nudge 是关键词,不是理解。** 收工/开工检测是正则,可能被无关的"继续"误触发,也可能漏掉它不认识的说法。
- **按会话设计,不是知识库。** 它带的是跨中断的工作状态,不是长期项目事实库(那用下面的通用框架)。

**不是竞品:** 通用记忆框架([mem0](https://mem0.ai)、[Letta](https://github.com/letta-ai/letta)、官方[知识图谱 memory server](https://www.npmjs.com/package/@modelcontextprotocol/server-memory))解决的是*另一个*问题 —— 靠 LLM 主动调 tool、通常基于向量/图数据库,记住关于世界/用户的事实。本插件记的是*你的工作状态*。两者可以并用。

## 安全与安全发布

从私有工作流蒸馏而来,自带脱敏门:

```bash
scripts/sanitize-check.sh     # exit 0 = 干净,exit 3 = 别发布
```

公司专有词放进 `scripts/.denylist`(git-ignored;拷 `scripts/denylist.example`)。

## License

[MIT](./LICENSE)
