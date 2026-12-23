# linux-dictate

Push-to-talk style dictation for Linux desktops, fully local. Press a key to start,
press it again to stop; text is typed into whatever window has focus as you speak.

- **Engine:** [whisper.cpp](https://github.com/ggml-org/whisper.cpp), run as a local server so the model stays loaded.
- **Typing:** [ydotool](https://github.com/ReimuNotDead/ydotool) (works on Wayland and X11, through the kernel input layer).
- **Recording:** PipeWire (`pw-record`), with `arecord` as a fallback.
- **Tray indicator (optional):** a small PyQt6 app that shows a red dot while dictating.

## Requirements

| Tool | Arch / CachyOS | Debian / Ubuntu |
|---|---|---|
| whisper.cpp server (`whisper-server`) | `whisper-cpp` | build from source |
| ydotool | `ydotool` | `ydotool` |
| PipeWire recorder (`pw-record`) | `pipewire` | `pipewire-bin` |
| PyQt6 (tray only) | `python-pyqt6` | `python3-pyqt6` |

## Install

```sh
git clone https://github.com/kai4avaya/linux-dictate
cd linux-dictate
./install.sh                       # DICTATE_MODEL_NAME=small.en ./install.sh for better accuracy
sudo usermod -aG input "$USER"     # ydotool needs this; log out and back in afterwards
```

`install.sh` downloads the model, installs the scripts to `~/.local/bin`, and enables the
`whisper-server` user service on `127.0.0.1:8177`.

## Bind a key

Bind any key to `~/.local/bin/dictate` in your desktop's shortcut settings.

- **KDE:** System Settings → Keyboard → Shortcuts → Add Custom Shortcut → Command.
- **GNOME:** Settings → Keyboard → Custom Shortcuts.
- **Sway / Hyprland:** add a `bindsym` / `bind` line that runs `dictate`.

Some laptops send a media keycode for the F-row (for example F12 sending *Bookmarks*). If a
key does nothing, press it and check what key name your desktop records.

The tray tooltip and menu show the bound key. On KDE it is read from your shortcut settings (the
custom shortcut must be named `dictate`); on other desktops, set `DICTATE_SHORTCUT` (for example
`Super+D`) in the tray's environment.

## Settings

Environment variables, read by `dictate` at each start:

| Variable | Default | Meaning |
|---|---|---|
| `DICTATE_SERVER` | `http://127.0.0.1:8177/inference` | whisper.cpp server endpoint |
| `DICTATE_CHUNK` | `3` | seconds per audio slice (lower = faster text, more split words) |
| `DICTATE_TYPER` | `ydotool type` | command that types its last argument; e.g. `wtype` on wlroots compositors |

Each slice is transcribed in the background while the next one records, and results are typed in order.
Silence and sound tags such as `(wind blowing)` or `[BLANK_AUDIO]` are dropped, and short noise
phrases Whisper invents for silence (for example "you") are skipped.

## Logs

Each typed or skipped slice is appended to `$XDG_RUNTIME_DIR/dictate.log`.

## Limits

- Dictation runs in slices, so text appears a few seconds after you speak, not word by word.
- Words that fall on a slice boundary can be split or misheard. Longer slices are more accurate but slower.
- The model runs on the CPU by default. A GPU build of whisper.cpp is faster but not configured here.

## Uninstall

```sh
systemctl --user disable --now whisper-server
rm -f ~/.local/bin/dictate ~/.local/bin/dictate-tray ~/.config/autostart/dictate-tray.desktop \
      ~/.config/systemd/user/whisper-server.service ~/.config/dictate/env
```
