#!/bin/bash
# Install or remove claude-notify for the current user (Fedora KDE; any Linux with PipeWire works).
#
#   ./install.sh            install, or re-install after changes (idempotent)
#   ./install.sh update     git pull --ff-only, then install
#   ./install.sh uninstall  remove the hooks, the command and the menu entry (your config stays)
#
# The script is copied (not linked) to ~/.local/bin, so the installed tool keeps working
# even if this directory is moved or deleted. Claude Code updates (dnf / Discover) never
# touch ~/.claude/settings.json, where the hooks live.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
BIN="$HOME/.local/bin/claude-notify"
DESKTOP="${XDG_DATA_HOME:-$HOME/.local/share}/applications/claude-notify-sound.desktop"
SETTINGS="$HOME/.claude/settings.json"
HOOK_CMD="$BIN hook"

pkg_of() {
    case "$1" in
        pw-play) echo pipewire-utils ;;
        notify-send) echo libnotify ;;
        *) echo "$1" ;;
    esac
}

check_deps() {
    local missing=() t
    for t in jq pw-play notify-send kdialog; do
        command -v "$t" >/dev/null || missing+=("$t")
    done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "Missing: ${missing[*]}"
        echo "Install with: sudo dnf install $(for t in "${missing[@]}"; do pkg_of "$t"; done | tr '\n' ' ')"
        # jq is required to edit settings.json; the rest only degrade gracefully.
        command -v jq >/dev/null || exit 1
    fi
}

# edit_settings JQ_FILTER: apply a jq filter to settings.json atomically, with a backup.
edit_settings() {
    # Edit the real file, so a symlinked settings.json (dotfile managers) stays a symlink.
    [ -L "$SETTINGS" ] && SETTINGS=$(readlink -f -- "$SETTINGS")
    mkdir -p "$(dirname "$SETTINGS")"
    [ -s "$SETTINGS" ] || echo '{}' > "$SETTINGS"
    jq -e . "$SETTINGS" >/dev/null || { echo "$SETTINGS is not valid JSON, not touching it" >&2; exit 1; }
    cp -p "$SETTINGS" "$SETTINGS.bak-claude-notify"
    local tmp
    tmp=$(mktemp "$SETTINGS.XXXXXX")
    jq --arg cmd "$HOOK_CMD" "$1" "$SETTINGS" > "$tmp"
    chmod --reference="$SETTINGS" "$tmp"
    mv -f "$tmp" "$SETTINGS"
}

# Drop every hook entry that runs claude-notify (in any event), then empty containers.
REMOVE_FILTER='
  if (.hooks | type) == "object" then
    .hooks |= with_entries(
        if (.value | type) == "array" then
          .value |= (map(if (.hooks | type) == "array"
                         then .hooks |= map(select((.command // "") | test("claude-notify") | not))
                         else . end)
                     | map(select((.hooks | type) != "array" or (.hooks | length) > 0)))
        else . end)
    | .hooks |= with_entries(select(.value != []))
    | if .hooks == {} then del(.hooks) else . end
  else . end'

# Stop: Claude finished. Notification: permission prompts, MCP/agent input requests and
# (optionally) the idle reminder. PreToolUse: a question to you, or a plan to approve.
# PostToolUse: that question/plan was answered, so the next permission prompt is announced.
ADD_FILTER="$REMOVE_FILTER"'
  | {"type": "command", "command": $cmd, "timeout": 10} as $h
  | .hooks.Stop = ((.hooks.Stop // []) + [{"hooks": [$h]}])
  | .hooks.Notification = ((.hooks.Notification // []) + [{
        "matcher": "permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input|idle_prompt",
        "hooks": [$h]}])
  | .hooks.PreToolUse = ((.hooks.PreToolUse // []) + [{"matcher": "AskUserQuestion|ExitPlanMode", "hooks": [$h]}])
  | .hooks.PostToolUse = ((.hooks.PostToolUse // []) + [{"matcher": "AskUserQuestion|ExitPlanMode", "hooks": [$h]}])'

do_install() {
    check_deps
    install -Dm755 "$ROOT/bin/claude-notify" "$BIN"
    echo "Installed $BIN"

    mkdir -p "$(dirname "$DESKTOP")"
    sed "s|@BIN@|$BIN|g" "$ROOT/share/claude-notify-sound.desktop" > "$DESKTOP"
    command -v update-desktop-database >/dev/null && update-desktop-database -q "$(dirname "$DESKTOP")" 2>/dev/null || true
    echo "Installed menu entry: Claude Code notification sound"

    if [ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/claude-notify/config" ]; then
        "$BIN" set /usr/share/sounds/ocean/stereo/completion-success.oga >/dev/null
        echo "Created default config (Ocean completion-success)"
    fi

    edit_settings "$ADD_FILTER"
    echo "Hooks (Stop, Notification, PreToolUse, PostToolUse) registered in $SETTINGS (backup: $SETTINGS.bak-claude-notify)"
    echo
    "$BIN" status
    echo
    echo "Takes effect right away, also in running Claude Code sessions. Try it now: claude-notify test"
}

do_uninstall() {
    if [ -e "$SETTINGS" ] && command -v jq >/dev/null; then
        edit_settings "$REMOVE_FILTER"
        echo "Removed the claude-notify hooks from $SETTINGS"
    fi
    rm -f "$BIN" "$DESKTOP"
    echo "Removed $BIN and the menu entry. Config kept in ${XDG_CONFIG_HOME:-$HOME/.config}/claude-notify/"
}

case "${1:-install}" in
    install) do_install ;;
    update) git -C "$ROOT" pull --ff-only && exec "$ROOT/install.sh" install ;;
    uninstall) do_uninstall ;;
    *) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
