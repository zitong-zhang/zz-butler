# zz-butler: 常驻 AI 管家入口函数（放进 ~/.zshrc）
# 依赖：tmux、claude（Claude Code CLI）、python3
# 可选覆盖：
#   export ZZ_HOME="$HOME/.zz"
#   export ZZ_SESSION="zz"
#   export ZZ_CLAUDE_FLAGS="--dangerously-skip-permissions"

zz() {
    local zz_home="${ZZ_HOME:-$HOME/.zz}"
    local zz_sess="${ZZ_SESSION:-zz}"
    local claude_flags="${ZZ_CLAUDE_FLAGS:---dangerously-skip-permissions}"
    local msg="$*" pane i created=0

    mkdir -p "$zz_home"

    if ! tmux has-session -t "$zz_sess" 2>/dev/null; then
        tmux new-session -d -s "$zz_sess" -c "$zz_home" || return 1
        tmux send-keys -t "$zz_sess" "claude $claude_flags" Enter
        created=1
    fi

    if [[ -n "$msg" ]]; then
        if (( created )); then
            for i in {1..30}; do
                pane=$(tmux capture-pane -p -t "$zz_sess" 2>/dev/null)
                if [[ "$pane" == *"❯"* || "$pane" == *"bypass permissions"* ]]; then
                    break
                fi
                sleep 0.3
            done
        fi
        tmux send-keys -t "$zz_sess" -l -- "$msg"
        tmux send-keys -t "$zz_sess" Enter
    fi

    # 后台静默恢复上次 cmux 工作区快照并刷新快照（用 &! 禁止 zsh 退出后在聊天框打印 job done）
    if command -v zz-restore-workspaces >/dev/null 2>&1 && command -v zz-workspaces-snapshot >/dev/null 2>&1; then
        ( sleep 1
          python3 "$HOME/.local/bin/zz-restore-workspaces" </dev/null >>"$zz_home/workspaces-restore.log" 2>&1
          ZZ_SNAPSHOT_FORCE=1 python3 "$HOME/.local/bin/zz-workspaces-snapshot" </dev/null >/dev/null 2>&1 ) &!
    fi

    if [[ -n "$TMUX" ]]; then
        tmux switch-client -t "$zz_sess"
    else
        tmux -u attach-session -t "$zz_sess"   # -u 强制 UTF-8，防止手机 SSH 中文乱码
    fi
}

# SSH 远程登录兜底 UTF-8 locale（手机 Termius / Blink 等常不带 LANG）
if [[ -z "$LANG" || ( "$LANG" != *[Uu][Tt][Ff]-8* && "$LANG" != *[Uu][Tt][Ff]8* ) ]]; then
    export LANG=en_US.UTF-8
fi
