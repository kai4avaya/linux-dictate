# linux-dictate

Push-to-talk style dictation for Linux desktops, fully local. Press a key to start,
press it again to stop; text is typed into whatever window has focus as you speak.

- **Engine:** [tinyasr](https://github.com/dkaraush/tinyasr), streaming on the CPU; words are typed as you speak.
- **Fallback engine (optional):** [whisper.cpp](https://github.com/ggml-org/whisper.cpp), run as a local server.
- **Typing:** [ydotool](https://github.com/ReimuNotDead/ydotool) (works on Wayland and X11, through the kernel input layer).
- **Recording:** PipeWire (`pw-record`), with `arecord` as a fallback.
- **Tray indicator (optional):** a small PyQt6 app that shows a red dot while dictating.

## Requirements

| Tool | Arch / CachyOS | Debian / Ubuntu |
|---|---|---|
| Rust (`cargo`, 2024 edition) and `git` | `rust` `git` | [rustup](https://rustup.rs), `git` |
| ydotool | `ydotool` | `ydotool` |
| PipeWire recorder (`pw-record`) | `pipewire` | `pipewire-bin` |
| PyQt6 (tray only) | `python-pyqt6` | `python3-pyqt6` |
| whisper.cpp server (`whisper-server`, fallback only) | `whisper-cpp` | build from source |

## Install

```sh
git clone https://github.com/kai4avaya/linux-dictate
cd linux-dictate
./install.sh
sudo usermod -aG input "$USER"     # ydotool needs this; log out and back in afterwards
```

`install.sh` downloads tinyasr and its English model, builds `dictate-stream`, and installs everything to
`~/.local/bin`. If `whisper-server` is present it also sets up the Whisper fallback, without starting it.

## Switch engine

```sh
dictate --use whisper    # starts the whisper-server user service on 127.0.0.1:8177
dictate --use tinyasr    # back to the default; stops whisper-server
```

The choice is saved in `~/.config/dictate/env` and applies from the next start. Only the engine in use
runs: tinyasr needs no server.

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
| `DICTATE_ENGINE` | saved choice, else `tinyasr` | `tinyasr` or `whisper` |
| `DICTATE_SETTLE` | `3` | tinyasr only: how many later words must be heard before a word is typed (lower = faster, more mistakes); `sentence` waits for whole sentences |
| `DICTATE_SERVER` | `http://127.0.0.1:8177/inference` | Whisper only: server endpoint |
| `DICTATE_CHUNK` | `3` | Whisper only: seconds per audio slice (lower = faster text, more split words) |
| `DICTATE_TYPER` | `ydotool type`, sped up | command that types its last argument; e.g. `wtype` on wlroots compositors |

With Whisper, each slice is transcribed in the background while the next one records, and results are typed in order.
Silence and sound tags such as `(wind blowing)` or `[BLANK_AUDIO]` are dropped, and short noise
phrases Whisper invents for silence (for example "you") are skipped.

## Logs

Everything typed (and each slice Whisper skips) is appended to `$XDG_RUNTIME_DIR/dictate.log`.

## Limits

- Words appear a second or two after you say them; the last few of a sentence come when you pause.
- Typed text is never corrected, so a word the engine changes its mind about later stays as it was.
- Rare names and technical terms can be misspelled.
- Whisper works in slices: words on a slice boundary can be split or misheard. Larger models than `base.en`
  may be too slow for live use on a laptop CPU.

## Uninstall

```sh
systemctl --user disable --now whisper-server
rm -f ~/.local/bin/dictate ~/.local/bin/dictate-stream ~/.local/bin/dictate-tray ~/.config/autostart/dictate-tray.desktop \
      ~/.config/systemd/user/whisper-server.service ~/.config/dictate/env
rm -rf ~/.local/share/tinyasr
```
