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

- **Two sounds:** one for "finished" and one for "needs you", so you can tell them apart without looking. Pick from every installed sound theme (Oxygen, Ocean, freedesktop) or use any `.oga/.ogg/.wav/.flac/.mp3/.opus` file.
- **No double alerts:** a question or plan approval that also raises a permission prompt is announced once.
- **Quiet while you're watching:** no alert while Claude's window, and in Konsole its tab, is focused. See [Mute while you're watching](#mute-while-youre-watching).
- **Click to jump there:** clicking a popup brings Claude's window, and in Konsole its tab, to the front. See [Click a popup to jump to Claude](#click-a-popup-to-jump-to-claude).
- **Never blocks Claude:** the hook prints nothing, returns quickly and always exits 0.

## Install

**Needs:** `jq`, `pipewire-utils` (pw-play), `libnotify` (notify-send) and, for muting while you watch, `python3-gobject`. A standard Fedora KDE install already has all of them. If one is missing, the installer prints the `dnf install` line for it.

```bash
git clone <repo-url> claude-notif
cd claude-notif
./install.sh            # copies the command to ~/.local/bin and adds the Claude Code hooks
claude-notif test       # hear and see both alerts
claude-notif --help     # all commands
```

It takes effect right away, including in Claude Code sessions that are already running. Claude Code reloads hooks from `settings.json` when that file changes.

If `~/.local/bin` is not on your PATH and fish is your login shell, the installer adds it with `fish_add_path`. For other shells it tells you to add it. An installation of the older `claude-notify` is migrated: the config moves to the new folder and the old command is removed.

## Change the sound

```bash
claude-notif sounds                                 # list installed sounds by name; marks the ones in use
claude-notif play Oxygen-Sys-App-Positive           # preview one
claude-notif set ocean/completion-success           # sound for "finished" (plays it to confirm)
claude-notif set --attention ocean/dialog-question  # sound for "needs you"
claude-notif set ~/Music/ding.ogg                   # any file works too
```

- **Other settings:** edit `~/.config/claude-notif/config`. A config created by an older version keeps working; missing keys use the defaults below.

  ```ini
  SOUND=/usr/share/sounds/ocean/stereo/completion-success.oga        # Claude finished
  ATTENTION_SOUND=/usr/share/sounds/ocean/stereo/dialog-question.oga # Claude needs you
  VOLUME=1.0            # 0.0 - 1.0
  SOUND_ENABLED=yes
  POPUP_ENABLED=yes
  ATTENTION_ENABLED=yes # announce permission prompts, questions, plan approval, MCP input
  IDLE_REMINDER=no      # remind again when Claude is still waiting ~60 s after finishing
  MUTE_WHEN_FOCUSED=yes # no alert while you are looking at Claude's window or tab
  REPLAY_MUTED=no       # replay a muted "finished" alert ~60 s later if you have looked away
  CLICK_TO_FOCUS=yes    # clicking a popup brings Claude's window and tab to the front
  POPUP_TIMEOUT_MS=6000
  ICON=emblem-success
  ATTENTION_ICON=dialog-question
  LOG_EVENTS=no         # yes: log every hook event to ~/.local/state/claude-notif/events.log
  ```

**Check the setup:** `claude-notif status` shows the config, which hooks are installed, whether focus detection works and when an alert last fired.

## Mute while you're watching

On by default: if the window running that Claude session is the active one, the alert is skipped, because you're already looking at it. In Konsole the tab has to be the visible one too. Claude running in another tab or window still alerts you.

```bash
claude-notif focus          # toggle it and print the new state
claude-notif focus on|off   # set it
```

**Replay (off by default):** with `REPLAY_MUTED=yes`, a muted "finished" alert plays when Claude Code sends its idle notice (about 60 s without a reply), but only if you are no longer looking at Claude's window by then: you switched elsewhere or the screen is locked. While you stay on the window reading, it never fires. KDE can't report idle time, so walking away with the window focused and the screen unlocked gets no alert either way.

**Where it works:** KDE Plasma (Wayland or X11), with Claude in a terminal window or an IDE. It asks KWin for the active window through a short-lived KWin script, which takes about 0.3 s. When it can't tell, for example on another desktop or inside tmux or ssh, alerts always play.

## Click a popup to jump to Claude

Click the popup, or its entry in Plasma's notification history, and the window running that Claude session comes to the front. If it is minimized it is restored. In Konsole, Claude's tab becomes the visible one.

- **One live popup per session:** when the same Claude session alerts again, the older popup is closed, since it is out of date. Popups from other sessions stay.
- **How long it works:** a small helper waits in the background for the click. It stops when you click or dismiss the popup, or after 4 hours; the popup is then closed too. The hook itself still returns at once.
- **Turn it off:** set `CLICK_TO_FOCUS=no` for a plain popup. Without `python3-gobject` you also get a plain popup, just not clickable.

## How it hooks in

The installer adds one command, `claude-notif hook`, to four [Claude Code hook](https://code.claude.com/docs/en/hooks) events. The event name in the hook's input decides what to announce.

- **`Stop`:** Claude finished its turn.
- **`Notification`**, matcher `permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input|idle_prompt`: a permission prompt, or an MCP server or agent asking for input. Claude Code sends `permission_prompt` after about 6 s without you typing, so a prompt you answer right away makes no noise.
- **`PreToolUse`**, matcher `AskUserQuestion|ExitPlanMode`: Claude is about to ask you a question or show you a plan to approve. The alert comes as soon as the dialog opens. Other tools never reach the script.
- **`PostToolUse`**, same matcher: you answered the question or approved the plan. This plays nothing. It only ends the "no double alerts" window, so a permission prompt right after you approve a plan still alerts you.

## Why it needs no maintenance

- **The hooks:** they live in `~/.claude/settings.json`. That file is user data, and updates of the `claude-code` package (dnf or Discover) never touch it.
- **The command:** it is **copied** to `~/.local/bin/claude-notif`, so it doesn't depend on this checkout staying where it is.
- **The sounds:** they come from Fedora's own packages (`ocean-sound-theme`, `oxygen-sounds`, `sound-theme-freedesktop`), which are updated with the system. If the chosen file ever disappears, the tool falls back to Ocean *completion-success*, then to freedesktop *complete*.

## Update / uninstall

```bash
./install.sh update      # git pull --ff-only, then install again (safe to repeat)
./install.sh uninstall   # removes the hooks and the command; keeps your config
```

The installer edits `~/.claude/settings.json` with `jq` and leaves your other settings as they are. Before each change it writes a backup to `~/.claude/settings.json.bak-claude-notif`.

## License

MIT
