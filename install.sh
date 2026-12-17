#!/bin/bash
# Install or remove claude-notif for the current user (Fedora KDE; any Linux with PipeWire works).
#
#   ./install.sh            install, or re-install after changes (idempotent)
#   ./install.sh update     git pull --ff-only, then install
#   ./install.sh uninstall  remove the hooks and the command (your config stays)
#
# The script is copied (not linked) to ~/.local/bin, so the installed tool keeps working
# even if this directory is moved or deleted. Claude Code updates (dnf / Discover) never
# touch ~/.claude/settings.json, where the hooks live.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
BIN="$HOME/.local/bin/claude-notif"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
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
    for t in jq pw-play notify-send; do
        command -v "$t" >/dev/null || missing+=("$t")
    done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "Missing: ${missing[*]}"
        echo "Install with: sudo dnf install $(for t in "${missing[@]}"; do pkg_of "$t"; done | tr '\n' ' ')"
        # jq is required to edit settings.json; the rest only degrade gracefully.
        command -v jq >/dev/null || exit 1
    fi
    # Only for MUTE_WHEN_FOCUSED; without it alerts simply always play.
    python3 -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null ||
        echo "Optional: sudo dnf install python3-gobject   (needed to mute alerts while Claude's window is focused)"
}

# edit_settings JQ_FILTER: apply a jq filter to settings.json atomically, with a backup.
edit_settings() {
    # Edit the real file, so a symlinked settings.json (dotfile managers) stays a symlink.
    [ -L "$SETTINGS" ] && SETTINGS=$(readlink -f -- "$SETTINGS")
    mkdir -p "$(dirname "$SETTINGS")"
    [ -s "$SETTINGS" ] || echo '{}' > "$SETTINGS"
    jq -e . "$SETTINGS" >/dev/null || { echo "$SETTINGS is not valid JSON, not touching it" >&2; exit 1; }
    cp -p "$SETTINGS" "$SETTINGS.bak-claude-notif"
    local tmp
    tmp=$(mktemp "$SETTINGS.XXXXXX")
    jq --arg cmd "$HOOK_CMD" "$1" "$SETTINGS" > "$tmp"
    chmod --reference="$SETTINGS" "$tmp"
    mv -f "$tmp" "$SETTINGS"
}

# Drop every hook entry that runs claude-notif (in any event), then empty containers.
REMOVE_FILTER='
  if (.hooks | type) == "object" then
    .hooks |= with_entries(
        if (.value | type) == "array" then
          .value |= (map(if (.hooks | type) == "array"
                         then .hooks |= map(select((.command // "") | test("claude-notif") | not))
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

# Older versions were called claude-notify and also had an app-menu entry.
migrate_old_names() {
    local d
    for d in "$CONFIG_HOME" "$STATE_HOME"; do
        if [ -d "$d/claude-notify" ] && [ ! -e "$d/claude-notif" ]; then
            mv "$d/claude-notify" "$d/claude-notif"
            echo "Moved $d/claude-notify to $d/claude-notif"
        fi
    done
    rm -f "$HOME/.local/bin/claude-notify" \
        "${XDG_DATA_HOME:-$HOME/.local/share}/applications/claude-notify-sound.desktop"
}

# Make "claude-notif" work from any terminal. Fedora's bash already has ~/.local/bin on
# PATH; fish does not, so add it there (fish_add_path is idempotent and applies to
# running fish sessions too).
ensure_on_path() {
    local dir=${BIN%/*}
    case ":$PATH:" in *":$dir:"*) return 0 ;; esac
    if command -v fish >/dev/null && [ "$(basename "$(getent passwd "$USER" | cut -d: -f7)")" = fish ]; then
        # Run from another shell, PATH above is not fish's: ask fish itself. (fish_add_path
        # returns 1 when there is nothing to add, which must not abort the install.)
        if fish -c "contains -- $(printf '%q' "$dir") \$PATH" 2>/dev/null; then
            return 0
        elif fish -c "fish_add_path --universal $(printf '%q' "$dir")" 2>/dev/null; then
            echo "Added $dir to your fish PATH (fish_add_path)"
        else
            echo "Note: could not add $dir to your fish PATH; run: fish_add_path $dir"
        fi
    else
        echo "Note: $dir is not on your PATH. Add it to run claude-notif by name."
    fi
}

do_install() {
    check_deps
    migrate_old_names
    install -Dm755 "$ROOT/bin/claude-notif" "$BIN"
    echo "Installed $BIN"
    ensure_on_path

    if [ ! -e "$CONFIG_HOME/claude-notif/config" ]; then
        "$BIN" focus on >/dev/null
        echo "Created default config in $CONFIG_HOME/claude-notif/config"
    fi

    edit_settings "$ADD_FILTER"
    echo "Hooks (Stop, Notification, PreToolUse, PostToolUse) registered in $SETTINGS (backup: $SETTINGS.bak-claude-notif)"
    echo
    "$BIN" status
    echo
    echo "Takes effect right away, also in running Claude Code sessions."
    echo "Try it now: claude-notif test     All commands: claude-notif --help"
}

do_uninstall() {
    if [ -e "$SETTINGS" ] && command -v jq >/dev/null; then
        edit_settings "$REMOVE_FILTER"
        echo "Removed the claude-notif hooks from $SETTINGS"
    fi
    rm -f "$BIN"
    echo "Removed $BIN. Config kept in $CONFIG_HOME/claude-notif/"
}

case "${1:-install}" in
    install) do_install ;;
    update) git -C "$ROOT" pull --ff-only && exec "$ROOT/install.sh" install ;;
    uninstall) do_uninstall ;;
    *) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
