#!/bin/zsh
# zz-butler 一键安装脚本（幂等、不覆盖已有配置）
# 用法：
#   ./install.sh          默认复制脚本到 ~/.local/bin 并初始化 ~/.zz/
#   ./install.sh --link   使用软链接安装（方便 git pull 同步更新）
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="$HOME/.local/bin"
ZZ_DIR="$HOME/.zz"
MODE="copy"

if [[ "${1:-}" == "--link" ]]; then
    MODE="link"
elif [[ -n "${1:-}" ]]; then
    echo "用法: $0 [--link]" >&2
    exit 1
fi

echo "=== zz-butler 安装开始 ==="
echo "仓库目录: $REPO_DIR"
echo "目标目录: $BIN_DIR"
echo "管家目录: $ZZ_DIR"

# 1. 检查核心依赖
missing=()
for cmd in tmux python3 claude; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        missing+=("$cmd")
    fi
done
if ! command -v cmux >/dev/null 2>&1 && [[ ! -x /Applications/cmux.app/Contents/Resources/bin/cmux ]]; then
    missing+=("cmux")
fi
if (( ${#missing[@]} > 0 )); then
    echo "⚠ 缺少以下核心配套程序（脚本仍会先装好，但运行前请先安装它们）：${missing[*]}" >&2
else
    echo "✓ 核心依赖检查通过（tmux / python3 / claude / cmux）"
fi

# 2. 安装脚本到 ~/.local/bin
mkdir -p "$BIN_DIR" "$ZZ_DIR/events" "$ZZ_DIR/bg-projects"
chmod 700 "$ZZ_DIR"

for src in "$REPO_DIR"/bin/*; do
    name="$(basename "$src")"
    dst="$BIN_DIR/$name"
    if [[ "$MODE" == "link" ]]; then
        ln -sfn "$src" "$dst"
    else
        cp -f "$src" "$dst"
        chmod +x "$dst"
    fi
    echo "  [bin] $dst"
done

# 3. 初始化 ~/.zz/CLAUDE.md（已有则不覆盖）
if [[ ! -f "$ZZ_DIR/CLAUDE.md" ]]; then
    cp "$REPO_DIR/templates/butler-CLAUDE.md" "$ZZ_DIR/CLAUDE.md"
    echo "✓ 已初始化管家规约：$ZZ_DIR/CLAUDE.md"
else
    echo "• 保留已有 $ZZ_DIR/CLAUDE.md（如需参考最新版请看 $REPO_DIR/templates/butler-CLAUDE.md）"
fi

# 4. 初始化 ~/.config/projstatus.json（已有则不覆盖）
mkdir -p "$HOME/.config"
if [[ ! -f "$HOME/.config/projstatus.json" ]]; then
    cp "$REPO_DIR/templates/projstatus.example.json" "$HOME/.config/projstatus.json"
    echo "✓ 已初始化项目分类模板：$HOME/.config/projstatus.json"
fi

cat <<'EOF'

=== 安装完成！接下来的手动配置步骤 ===

1) 把管家入口函数加入 ~/.zshrc（确保 ~/.local/bin 在 PATH 中）：
   cat templates/zz.zsh >> ~/.zshrc
   source ~/.zshrc

2) （推荐）把全局项目协作片段合并进 ~/CLAUDE.md：
   参考 templates/global-CLAUDE-snippet.md

3) （推荐）把项目事件记录钩子加进 ~/.claude/settings.json 的 hooks.Stop：
   {
     "hooks": {
       "Stop": [
         {
           "hooks": [
             {
               "type": "command",
               "command": "/Users/<你的用户名>/.local/bin/zz-project-event",
               "timeout": 10
             }
           ]
         }
       ]
     }
   }

4) （可选）启用飞书私聊双向通道：
   - 安装并登录 lark-cli（https://github.com/larksuite/cli）
   - 复制 templates/feishu.config.example.json 到 ~/.zz/feishu/config.json 并填入你自己的 allowed_open_id
   - 复制 templates/feishu-bridge.launchd.example.plist 到 ~/Library/LaunchAgents/（替换 USER 为你的用户名）
   - 在 ~/.zz/.claude/settings.json 配好 zz-feishu-reply Stop 钩子后运行：zz-feishu on

5) 启动管家：
   直接在终端输入 zz 即可进入常驻管家会话。
EOF
