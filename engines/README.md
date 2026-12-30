# Engines

An engine turns speech into text. Each one is a folder here; `dictate` knows nothing about any of them
beyond this contract, so trying a new model means adding a folder, not changing `dictate`.

## The contract

`engines/NAME/engine` is an executable (any language) that takes one argument:

| Command | Does |
|---|---|
| `run` | Reads raw audio on stdin (16 kHz, mono, signed 16-bit little-endian) until it ends. Writes text on stdout, then exits. |
| `check` | Exits 0 if `run` would work now; otherwise prints why on stderr and exits non-zero. |
| `start` | Gets ready to be used, for example starts a server. Returns once it is ready. |
| `stop` | Undoes `start` and frees the memory. Must be harmless when nothing is running. |

Rules for the output of `run`:

- Each line is typed at once and exactly as it is, **including spaces**; the line break itself is not typed.
- Typed text cannot be taken back, so write only words that will not change.
- Flush after every line. End with a space, so that the next dictation does not run into this one.
- Prefer plain ASCII punctuation: `ydotool` cannot type curly quotes.
- Keep reading stdin while busy, or audio is lost. Errors go to stderr, which ends up in the log.

`engines/NAME/install.sh` is optional. It is run with the installed folder as its argument, to download
models or build programs. `./install.sh` then copies `engine` there.

Settings are `DICTATE_*` variables; those saved in `~/.config/dictate/env` are passed on to the engine.

## Adding one

The smallest engine, for a program that transcribes a whole recording at once (text comes when you stop):

```bash
#!/usr/bin/env bash
case "$1" in
  check) command -v my-asr >/dev/null || { echo "my-asr is not installed" >&2; exit 1; } ;;
  start|stop) ;;
  run) my-asr --rate 16000 - | tr '\n' ' '; echo ;;
esac
```

```sh
chmod +x engines/my-asr/engine
./install.sh my-asr
dictate --file sample.wav my-asr     # try it on a recording
dictate --file sample.wav tinyasr    # compare
dictate --use my-asr                 # switch
```

`tests/run.sh` checks `dictate` itself with a stand-in engine, microphone and keyboard.
