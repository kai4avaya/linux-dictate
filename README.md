# linux-dictate

Push-to-talk style dictation for Linux desktops, fully local. Press a key to start,
press it again to stop; text is typed into whatever window has focus as you speak.

- **Speech engine:** your choice, and [easy to replace](#choose-the-speech-engine). The default is
  [tinyasr](https://github.com/dkaraush/tinyasr), which types words as you speak.
- **Typing:** [ydotool](https://github.com/ReimuNotDead/ydotool) (works on Wayland and X11, through the kernel input layer).
- **Recording:** PipeWire (`pw-record`), with `arecord` as a fallback.
- **Tray indicator (optional):** a small PyQt6 app that shows a red dot while dictating.

## Requirements

| Tool | Arch / CachyOS | Debian / Ubuntu |
|---|---|---|
| ydotool | `ydotool` | `ydotool` |
| PipeWire recorder (`pw-record`) | `pipewire` | `pipewire-bin` |
| PyQt6 (tray only) | `python-pyqt6` | `python3-pyqt6` |
| **tinyasr engine:** Rust (`cargo`, 2024 edition), `git` | `rust` `git` | [rustup](https://rustup.rs), `git` |
| **whisper engine:** whisper.cpp (`whisper-server`) | `whisper-cpp` | build from source |

## Install

```sh
git clone https://github.com/kai4avaya/linux-dictate
cd linux-dictate
./install.sh                       # or: ./install.sh tinyasr whisper
sudo usermod -aG input "$USER"     # ydotool needs this; log out and back in afterwards
```

## Choose the speech engine

| Engine | Text appears | Word errors | Memory | Notes |
|---|---|---|---|---|
| **`tinyasr`** (default) | live, 1-2 s behind you | 7.8% | about 110 MB, only while dictating | no server |
| `whisper` | every 3 s | 18.8% | about 290 MB, always | [whisper.cpp](https://github.com/ggml-org/whisper.cpp) server on `127.0.0.1:8177`; `base.en` model |

Measured on 48 clips of read English (FLEURS, LibriSpeech) on a laptop CPU (i7-8550U). Whisper's errors
come mostly from cutting the audio into slices: on whole clips it made 8.1%.

```sh
./install.sh whisper              # install another engine (once)
dictate --engines                 # list the installed ones
dictate --use whisper             # switch; the choice is remembered
dictate --use tinyasr             # switch back
dictate --file talk.wav whisper   # print what an engine makes of a recording (needs ffmpeg)
```

Only the engine in use runs: switching stops the others. It applies from the next time you start dictating.

To use another Whisper model: `DICTATE_MODEL_NAME=tiny.en ./install.sh whisper`.

**Adding a new model** takes one folder with a small script: see [engines/README.md](engines/README.md).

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

Put them in `~/.config/dictate/env`, one `NAME=value` per line without quotes; they are read at each start.
Environment variables of the same name take precedence.

| Setting | Engine | Default | Meaning |
|---|---|---|---|
| `DICTATE_ENGINE` | | `tinyasr` | engine to use; set by `dictate --use` |
| `DICTATE_TYPER` | | `ydotool type`, sped up | command that types its last argument; e.g. `wtype` on wlroots compositors |
| `DICTATE_SETTLE` | tinyasr | `3` | how many later words must be heard before a word is typed (lower = faster, more mistakes); `sentence` waits for whole sentences |
| `DICTATE_TINYASR_MODEL` | tinyasr | `~/.local/share/tinyasr/en-ru-uk.tzf` | model file (full path); it must include English |
| `DICTATE_CHUNK` | whisper | `3` | whole seconds per audio slice (lower = faster text, more split words) |
| `DICTATE_MODEL` | whisper | set by `install.sh` | model file the server loads |
| `DICTATE_SERVER` | whisper | `http://127.0.0.1:8177/inference` | server endpoint |

## Logs

Everything typed is appended to `$XDG_RUNTIME_DIR/dictate.log`, with any engine errors.

## Limits

- With tinyasr, the last few words of a sentence come when you pause.
- Typed text is never corrected, so a word the engine changes its mind about later stays as it was.
- Rare names and technical terms can be misspelled.
- Whisper works in slices: words on a slice boundary can be split or misheard. Larger models than `base.en`
  may be too slow for live use on a laptop CPU.

## Uninstall

```sh
systemctl --user disable --now whisper-server
rm -f ~/.local/bin/dictate ~/.local/bin/dictate-tray ~/.config/autostart/dictate-tray.desktop \
      ~/.config/systemd/user/whisper-server.service ~/.config/dictate/env
rm -rf ~/.local/share/dictate ~/.local/share/tinyasr
```
