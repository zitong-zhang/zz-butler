# zz-butler

一套运行在 **macOS** 上的常驻 AI 管家（Chief-of-Staff Agent）工作流与 CLI 工具集：让一个住进 `tmux` 的常驻 **Claude Code** 担任总管，统一调度 **cmux** 里的多个 **Claude Code / Codex** 项目会话——支持安全跨窗口通信、锁屏后台起项目、重启自动恢复工作区、长任务防上下文膨胀平滑换壳、跨供应商安全切模型，以及可选的手机 SSH / 飞书私聊远程遥控。

---

## 为什么要做这套工作流？

当你同时在电脑上开 5–10 个 Claude Code / Codex 项目时，很快会撞上 6 个高频痛点：

1. **一屏多窗难统筹**：项目开多了记不清谁跑完了、谁报错了、谁在等拍板。
2. **跨窗口发消息容易撞车**：直接 `tmux send-keys` / `cmux send` 经常把消息插进你正在打的一半话里，或者把 Claude Code 输入框里那行灰色的自动补全建议误判成「用户在打字」导致死等。
3. **锁屏后 GUI 终端瘫痪**：`cmux` 底层依赖 Ghostty/Metal，macOS 一锁屏就建不出新终端，出门在外想让管家新开一个项目干一夜根本起不来。
4. **长任务把主会话撑爆**：多阶段大工程（写整本书、大规模重构、批量视觉 QA）如果把几十张截图和长日志直接读进主控会话，上下文体积暴涨、触发终端卡死。
5. **跨模型/跨接口切供应商翻车**：第三方切换工具容易覆盖 `~/.claude/settings.json` 里的钩子和自定义项；旧会话里残留的非标准块（如 `mcp_tool_use`）还会让严格校验的接口直接 400。
6. **离开电脑就没法指挥**：在通勤或会议间隙想给家里/办公室的 Mac 派个活、收份文件很不顺手。

`zz-butler` 用一套极简、透明、零黑盒的 Shell/Python 小工具把这些问题逐一拆解。

---

## 架构总览

```text
                ┌──────────────┐     ┌──────────────────────┐
   桌面端 ─────▶│ cmux (多窗)  │     │ 手机 Termius + SSH   │
                └──────┬───────┘     │ (经 Tailscale 内网)  │
                       │             └──────────┬───────────┘
                       ▼                        ▼
              ┌─────────────────────────────────────────────┐
              │       tmux 持久化主会话：zz（常驻管家）       │◀── (可选) 飞书私聊机器人
              │       ~/.zz/CLAUDE.md + 持久化 MEMORY.md     │     zz-feishu-bridge / reply
              └──────┬───────────────────────────────┬──────┘
                     │                               │
      zz-send / cmpj │ (未锁屏：cmux 工作区)          │ zz-bg (锁屏/后台：独立 tmux)
                     ▼                               ▼
        ┌────────────────────────┐      ┌────────────────────────┐
        │ 项目 A (Claude / Codex)│      │ 后台项目 C (tmux 独立) │
        │ ── zz-message ──▶ 管家 │      │ 解锁后 zz-bg open 接回 │
        └────────────────────────┘      └────────────────────────┘
                     │
                     ▼ (全局 Stop 钩子：zz-project-event，只落盘不打扰)
             ~/.zz/events/*.json ──▶ projstatus 一键看全盘进度
```

---

## 所需配套程序（必装 vs 推荐 vs 可选）

### 1. 核心必装（最小可运行闭环）

| 配套程序 | 作用 | 安装方式（macOS） |
|---|---|---|
| **macOS** | 脚本使用 `lsof`、`ps`、`launchd`、钥匙串 `security` 与 `Quartz` 锁屏检测 | Apple Silicon / Intel 均可 |
| **[cmux](https://cmux.dev/)** | 基于 Ghostty 的多工作区终端，提供 `cmux` CLI（`new-workspace` / `send` / `read-screen` / `tree`），是多项目可视工作台 | 安装 cmux.app，并在设置中将 Socket Control Mode 设为 `allowAll`（允许本地 CLI 控制） |
| **`tmux`** | 承载常驻管家会话 `zz` 与锁屏后台项目 `bg-*`，与 GUI 窗口解耦（重启 cmux 不丢管家会话） | `brew install tmux` |
| **[Claude Code](https://docs.anthropic.com/en/docs/claude-code)** | 管家本体与各项目主力 Agent（`claude` CLI） | 按官方文档安装并完成登录/接口配置 |
| **Python 3.9+** | 运行 `zz-send`、`zz-bg`、`projstatus`、`zz-feishu-*` 等脚本（仅用标准库） | macOS 自带或 `brew install python` |

> 提示：请确保 `cmux` 的 CLI 已在 `PATH` 中（通常位于 `/Applications/cmux.app/Contents/Resources/bin/cmux`），或在环境变量中指定 `ZZ_CMUX_BIN`。

### 2. 强烈推荐（多模型协同 & 手机远程）

| 配套程序 | 作用 | 安装方式 |
|---|---|---|
| **[OpenAI Codex CLI](https://developers.openai.com/codex)** | 通过 `codex-yolo` 启动 Codex，与 Claude 协同分工（例如 Codex 写代码/独立数理验算，Claude 统筹与复核） | 安装 ChatGPT / Codex 应用或 `@openai/codex` |
| **[Tailscale](https://tailscale.com/)** | 零公网暴露的私有内网穿透，配合手机端 **Termius / Blink** 随时 SSH 连回 Mac，敲 `zz` 或 `zz-bg attach` 操控所有项目 | Mac 与手机各装客户端并登录同一账号 |

### 3. 可选扩展（按需启用）

| 配套程序 | 对应功能 | 说明 |
|---|---|---|
| **[`lark-cli`](https://github.com/larksuite/cli)** | **飞书私聊双向通道**（`zz-feishu` / `zz-feishu-bridge` / `zz-feishu-reply`） | 在飞书开放平台建一个企业自建应用、开启机器人与 WebSocket 长连接（无需公网服务器），即可在手机飞书里发文字/图片/文件指挥管家并接收产物 |
| **`ffmpeg`** | 飞书回传视频（`.mp4/.mov`）自动抽封面图 | `brew install ffmpeg`（不发视频可忽略） |
| **本地语音 / 播报**（`sox`、`whisper-cli` 或 `sherpa-onnx` + `SenseVoice`、`edge-tts`） | 桌面语音输入与语音朗读回复 | 本仓库默认聚焦核心文本/飞书编排，方便按需外接语音 Hook |

---

## 快速开始

### 1. 克隆并安装脚本

```bash
git clone https://github.com/zitong-zhang/zz-butler.git
cd zz-butler
./install.sh
# 或用软链接方式（后续 git pull 自动生效）：
# ./install.sh --link
```

`install.sh` 会：
- 检查 `tmux / python3 / claude / cmux` 依赖；
- 把 `bin/` 下 15 个工具安装到 `~/.local/bin/`；
- 初始化 `~/.zz/CLAUDE.md` 和 `~/.config/projstatus.json`（**不覆盖你已有的文件**）。

### 2. 把 `zz()` 入口函数写入 `~/.zshrc`

```bash
cat templates/zz.zsh >> ~/.zshrc
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

> **细节说明**：`templates/zz.zsh` 里专门用 zsh 的 `&!`（disown）启动后台快照恢复，彻底避免 `tmux attach` 后 zsh 把 `[1] + done ...` 打进 Claude Code 输入框；同时自动兜底 `LANG=en_US.UTF-8`，防止手机 SSH 登录后中文全变下划线。

### 3. 配置全局协作规则与事件钩子（推荐）

1. **全局协作规则**：把 `templates/global-CLAUDE-snippet.md` 中的片段合并到 `~/CLAUDE.md`，这样你打开的每个 Claude Code 项目都知道怎么用 `zz-message` 与管家通信。
2. **项目进度事件钩子**：在 `~/.claude/settings.json` 的 `hooks.Stop` 中加入 `zz-project-event`（将路径替换为你的实际用户名）：

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "/Users/<你的用户名>/.local/bin/zz-project-event",
            "timeout": 10,
            "statusMessage": "记录本轮进展…"
          }
        ]
      }
    ]
  }
}
```

### 4. 启动管家

直接在终端输入：

```bash
zz
# 或附带第一条指令启动：
zz 帮我汇报一下现在开着的项目
```

也可以把 `cmux` 里新建一个名为 `zz` 的工作区，命令填 `tmux -u attach-session -t zz`，这样电脑端和手机 SSH 看到的永远是**同一个管家会话**。

---

## 目录与工具速查

### `bin/` 工具清单

| 脚本 | 用途 | 常用示例 |
|---|---|---|
| **`zz-send`** | 管家安全发消息给 `cmux` 里的 Claude Code 窗口（先查输入框，有字就等，绝不撞车） | `zz-send workspace:12 "请跑一遍单元测试"`<br>`zz-send workspace:12 x --check` |
| **`zz-message`** | 项目/脚本安全发消息给 `tmux` 里的管家（解析 ANSI 颜色码，区分灰色建议与真实输入） | `zz-message "【项目A】阶段一已完工"`<br>`ZZ_MESSAGE_REQUIRE_IDLE=1 zz-message "..."` |
| **`zz-input-state`** | 读取管家输入框真实状态：`ready` / `busy` / `typing` / `noinput` / `nosession` | `zz-input-state` |
| **`zz-bg`** | 锁屏/后台独立 `tmux` 启动与管理 Claude / Codex，解锁后一键接回 `cmux` | `zz-bg start claude ~/proj --name 某项目`<br>`zz-bg send 某项目 "请读 HANDOFF.md 开工"`<br>`zz-bg open --all` |
| **`cmpj`** | 在 `cmux` 新建工作区、预信任目录并秒启 Claude Code（默认 bypass） | `cmpj ~/proj "先读 README.md"` |
| **`codex-yolo`** | 自动定位本机 Codex 二进制并以免确认模式启动 | `codex-yolo resume <session-id>` |
| **`projstatus`** | 按 `~/.config/projstatus.json` 分组汇总全部 `cmux` 工作区与最新事件摘要 | `projstatus` |
| **`zz-project-event`** | 全局 `Stop` 钩子：每轮结束静默落盘一条事实摘要到 `~/.zz/events/` | 由 Claude Code Hook 自动调用 |
| **`zz-workspaces-snapshot`** | 只读记录当前 `cmux` 开着的窗口、目录与会话号到 `~/.zz/workspaces.json` | `zz-workspaces-snapshot` |
| **`zz-restore-workspaces`** | 重启或 `cmux` 重开后，按快照逐个恢复窗口与原会话（`--dry` 可演练） | `zz-restore-workspaces --dry` |
| **`zz-session-doctor`** | 跨接口切模型前体检旧会话非标准内容块，支持 `--fix` 无损生成修复副本 | `zz-session-doctor ~/proj --fix` |
| **`zz-provider`** | 多供应商/多模型登记与按全局/单项目切换，密钥只存 macOS 钥匙串 | `zz-provider list`<br>`zz-provider use <名> --dir ~/proj` |
| **`zz-feishu`** | 飞书私聊通道开关与状态排查（`launchd` 常驻） | `zz-feishu on\|off\|status\|log` |
| **`zz-feishu-bridge`** | 飞书长连接入站守护进程：单用户白名单校验、2.5 秒合批、图片/文件先暂存再随命令注入 | 由 `zz-feishu on` 托管 |
| **`zz-feishu-reply`** | 飞书轮 `Stop` 钩子：自动把管家回复发回飞书，支持 `[[飞书文件: /绝对路径]]` 回传图片/文件/视频 | 配置在 `~/.zz/.claude/settings.json` |

### `templates/` 配置模板

- `templates/butler-CLAUDE.md`：管家通用工作规约（装到 `~/.zz/CLAUDE.md` 后按你自己的工作习惯微调）
- `templates/global-CLAUDE-snippet.md`：放进 `~/CLAUDE.md` 的全局协作片段
- `templates/zz.zsh`：放进 `~/.zshrc` 的 `zz()` 入口函数
- `templates/projstatus.example.json`：`projstatus` 分组规则示例
- `templates/feishu.config.example.json` & `templates/feishu-bridge.launchd.example.plist`：可选飞书通道配置模板

---

## 进阶工作流技巧

### 1. 长任务「防上下文膨胀」总控模式
如果你要让一个总控 Agent 连续盯完十几个单元的工程（写整本书、大规模代码迁移、批量文档质检），可以沿用 `templates/butler-CLAUDE.md` 中的三条铁律：
- **状态全部落盘**：用 `CLAUDE.md`（长期规约）+ `PROGRESS.md`（进度表）+ `HANDOFF.md`（当前交接单）替代会话记忆；
- **主控会话零囤图**：所有截图审阅/长日志分析一律派生一次性 `claude -p` 子进程，只把纯文本 `.md` 结论返回主控；
- **每 N 单元平滑换壳**：每完成 2 个单元，更新交接单并用 `zz-message` 请管家新开干净总控无缝接力，彻底杜绝上下文膨胀和终端卡死。

### 2. 飞书私聊通道（可选）配置要点
1. 在[飞书开放平台](https://open.feishu.cn/)创建一个自建应用，开通机器人能力、`im:message` / `im:message.p2p_msg:readonly` / `im:resource` 权限，事件订阅选择**使用长连接接收事件**（`im.message.receive_v1`），无需公网域名或服务器。
2. 安装并登录 `lark-cli`，查出你本人的 `open_id`（`ou_...`），写入 `~/.zz/feishu/config.json`（权限 `600`）：
   ```json
   {
     "allowed_open_id": "ou_你的open_id",
     "chat_id": ""
   }
   ```
   > **安全设计**：`zz-feishu-bridge` 默认 fail-closed——未配置 `allowed_open_id` 时直接拒绝启动，且仅处理绑定者本人的私聊消息，绝不响应群聊或陌生人指令。
3. 把 `templates/feishu-bridge.launchd.example.plist` 中的 `USER` 替换为你的 macOS 用户名，存到 `~/Library/LaunchAgents/com.<你的用户名>.zz-feishu-bridge.plist`，并在 `~/.zz/.claude/settings.json` 配好 `zz-feishu-reply` Stop 钩子后运行 `zz-feishu on`。

### 3. 工作区定时快照（可选）
如果希望重启电脑或 `cmux` 崩溃后自动恢复所有开着的项目窗口，可以给 `zz-workspaces-snapshot` 配一个 macOS `launchd` 定时任务（如每 5 分钟运行一次）；每次敲 `zz` 时也会自动后台恢复 24 小时内的快照并刷新。

---

## 安全与隐私提醒

- **关于默认 bypass 模式**：`cmpj`、`zz-bg` 和 `templates/zz.zsh` 默认开启 Claude Code 的 `--dangerously-skip-permissions`（以及 Codex 的 YOLO 模式）以支持无人值守协作。请仅在你能承受风险的本地开发环境使用；若用于高敏环境，可在 `zz.zsh` 中设置 `export ZZ_CLAUDE_FLAGS=""` 改回逐项确认。
- **密钥管理**：`zz-provider` 绝不把 API Key 写入代码仓库或明文聊天记录，一律通过 macOS 钥匙串（`security add-generic-password`）存取。
- **隐私隔离**：运行态数据（`~/.zz/events/`、`workspaces.json`、`feishu/`、`bg-projects/`、`providers.json`）全部保存在本机用户目录下并设为 `0600/0700` 权限，切勿提交到任何公开仓库。

---

## License

[MIT](LICENSE)
