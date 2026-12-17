# claude-notif

A desktop notification plus a sound you choose whenever **Claude Code** finishes its work or needs you to continue. It is built for KDE Plasma 6 on Fedora and works on any Linux desktop with PipeWire and a notification daemon.

| When | Popup | Default sound |
|---|---|---|
| Claude finished its turn | **Claude finished · ‹project›** + first line of the reply | *Ocean · completion-success* |
| A permission prompt is waiting | **Claude needs your permission · ‹project›** + what it wants to do | *Ocean · dialog-question* |
| Claude asks you a question | **Claude has a question · ‹project›** + the question | *Ocean · dialog-question* |
| A plan is waiting for approval | **Claude wants you to approve a plan · ‹project›** | *Ocean · dialog-question* |
| An MCP server or agent asks for input | **Claude needs your input · ‹project›** | *Ocean · dialog-question* |
| Still idle ~60 s after finishing (off by default) | **Claude is waiting for you · ‹project›** | *Ocean · dialog-question* |

- **Two sounds:** one for "finished" and one for "needs you", so you can tell them apart without looking. The chooser lists every installed sound theme (Oxygen, Ocean, freedesktop) and also lets you browse for any `.oga/.ogg/.wav/.flac/.mp3/.opus` file.
- **No double alerts:** a question or plan approval that also raises a permission prompt is announced once.
- **Never blocks Claude:** the hook prints nothing, returns at once and always exits 0.

## Install

**Needs:** `jq`, `pipewire-utils` (pw-play), `libnotify` (notify-send) and `kdialog`. A standard Fedora KDE install already has all of them. If one is missing, the installer prints the `dnf install` line for it.

```bash
git clone <repo-url> claude-notif
cd claude-notif
./install.sh            # copies the command, adds the menu entry and the Claude Code hooks
claude-notify test      # hear and see both alerts
```

It takes effect right away, including in Claude Code sessions that are already running. Claude Code reloads hooks from `settings.json` when that file changes.

## Change the sound

- **From the menu:** open the app launcher and choose **Claude Code notification sound**. Pick which sound to change ("finished" or "needs you"), pick a sound to preview it, then confirm.
- **From a terminal:** `claude-notify choose [finish|attention]`, or `claude-notify set [--attention] /path/to/sound.oga`.
- **Other settings:** edit `~/.config/claude-notify/config`. A config created by an older version keeps working; missing keys use the defaults below.

  ```ini
  SOUND=/usr/share/sounds/ocean/stereo/completion-success.oga        # Claude finished
  ATTENTION_SOUND=/usr/share/sounds/ocean/stereo/dialog-question.oga # Claude needs you
  VOLUME=1.0            # 0.0 - 1.0
  SOUND_ENABLED=yes
  POPUP_ENABLED=yes
  ATTENTION_ENABLED=yes # announce permission prompts, questions, plan approval, MCP input
  IDLE_REMINDER=no      # remind again when Claude is still waiting ~60 s after finishing
  POPUP_TIMEOUT_MS=6000
  ICON=emblem-success
  ATTENTION_ICON=dialog-question
  LOG_EVENTS=no         # yes: log every hook event to ~/.local/state/claude-notify/events.log
  ```

**Check the setup:** `claude-notify status` shows the config, which hooks are installed and when one last fired.

## How it hooks in

The installer adds one command, `claude-notify hook`, to four [Claude Code hook](https://code.claude.com/docs/en/hooks) events. The event name in the hook's input decides what to announce.

- **`Stop`:** Claude finished its turn.
- **`Notification`**, matcher `permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input|idle_prompt`: a permission prompt, or an MCP server or agent asking for input. Claude Code sends `permission_prompt` after about 6 s without you typing, so a prompt you answer right away makes no noise.
- **`PreToolUse`**, matcher `AskUserQuestion|ExitPlanMode`: Claude is about to ask you a question or show you a plan to approve. The alert comes as soon as the dialog opens. Other tools never reach the script.
- **`PostToolUse`**, same matcher: you answered the question or approved the plan. This plays nothing. It only ends the "no double alerts" window, so a permission prompt right after you approve a plan still alerts you.

## Why it needs no maintenance

- **The hooks:** they live in `~/.claude/settings.json`. That file is user data, and updates of the `claude-code` package (dnf or Discover) never touch it.
- **The command:** it is **copied** to `~/.local/bin/claude-notify`, so it doesn't depend on this checkout staying where it is.
- **The sounds:** they come from Fedora's own packages (`ocean-sound-theme`, `oxygen-sounds`, `sound-theme-freedesktop`), which are updated with the system. If the chosen file ever disappears, the tool falls back to Ocean *completion-success*, then to freedesktop *complete*.

## Update / uninstall

```bash
./install.sh update      # git pull --ff-only, then install again (safe to repeat)
./install.sh uninstall   # removes the hooks, the command and the menu entry; keeps your config
```

The installer edits `~/.claude/settings.json` with `jq` and leaves your other settings as they are. Before each change it writes a backup to `~/.claude/settings.json.bak-claude-notify`.

## License

MIT
