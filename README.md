# claude-notif

A desktop notification plus a sound you choose, every time **Claude Code** finishes its work. It is built for KDE Plasma 6 on Fedora and works on any Linux desktop with PipeWire and a notification daemon.

- **Popup:** **"Claude finished · ‹project folder›"**, with the first line of Claude's reply.
- **Sound:** any sound file you like. The default is Plasma's own *Ocean · completion-success*. The chooser lists every installed sound theme (Oxygen, Ocean, freedesktop) and also lets you browse for any `.oga/.ogg/.wav/.flac/.mp3/.opus` file.
- **Never blocks Claude:** the hook returns at once and always exits 0.

## Install

**Needs:** `jq`, `pipewire-utils` (pw-play), `libnotify` (notify-send) and `kdialog`. A standard Fedora KDE install already has all of them. If one is missing, the installer prints the `dnf install` line for it.

```bash
git clone <repo-url> claude-notif
cd claude-notif
./install.sh            # copies the command, adds the menu entry and the Claude Code Stop hook
claude-notify test      # hear and see it
```

It takes effect right away, including in Claude Code sessions that are already running. Claude Code reloads hooks from `settings.json` when that file changes.

## Change the sound

- **From the menu:** open the app launcher and choose **Claude Code notification sound**. Pick a sound to preview it, then confirm.
- **From a terminal:** `claude-notify choose`, or `claude-notify set /path/to/sound.oga`.
- **Other settings:** edit `~/.config/claude-notify/config` to set the volume or to turn the sound or the popup on or off:

  ```ini
  SOUND=/usr/share/sounds/ocean/stereo/completion-success.oga
  VOLUME=1.0            # 0.0 - 1.0
  SOUND_ENABLED=yes
  POPUP_ENABLED=yes
  POPUP_TIMEOUT_MS=6000
  ICON=emblem-success
  ```

**Check the setup:** `claude-notify status` shows the config, whether the hook is installed and when it last fired.

## Why it needs no maintenance

- **The hook:** it is a [Claude Code Stop hook](https://docs.anthropic.com/en/docs/claude-code/hooks) in `~/.claude/settings.json`. That file is user data, and updates of the `claude-code` package (dnf or Discover) never touch it.
- **The command:** it is **copied** to `~/.local/bin/claude-notify`, so it doesn't depend on this checkout staying where it is.
- **The sounds:** they come from Fedora's own packages (`ocean-sound-theme`, `oxygen-sounds`, `sound-theme-freedesktop`), which are updated with the system. If the chosen file ever disappears, the tool falls back to Ocean *completion-success*, then to freedesktop *complete*.

## Update / uninstall

```bash
./install.sh update      # git pull --ff-only, then install again (safe to repeat)
./install.sh uninstall   # removes the hook, the command and the menu entry; keeps your config
```

The installer edits `~/.claude/settings.json` with `jq` and leaves your other settings as they are. Before each change it writes a backup to `~/.claude/settings.json.bak-claude-notify`.

## License

MIT
