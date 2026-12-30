#!/usr/bin/env bash
# Tests bin/dictate with stand-in engines, microphone and keyboard. Touches nothing outside a temporary folder.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d)
trap 'rm -rf "${T:?}"' EXIT
failed=0
ok() { if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1"; echo "     expected: $2"; echo "     got:      $3"; failed=1; fi; }

for v in $(compgen -v DICTATE_); do unset "$v"; done
export XDG_RUNTIME_DIR="$T/run" XDG_CONFIG_HOME="$T/config" DICTATE_ENGINES="$T/engines" DICTATE_TYPER=fake-type
export T PATH="$T/bin:$PATH"
mkdir -p "$T"/{run,bin,config/dictate,engines/one,engines/two,engines/broken}
CONFIG="$T/config/dictate/env"

# Microphone: endless silence in real time.
cat > "$T/bin/pw-record" <<'S'
#!/usr/bin/env bash
echo $$ > "$T/recorder"
while head -c 3200 /dev/zero; do sleep 0.1; done
S
printf '#!/usr/bin/env bash\nprintf "%%s" "$1" >> "$T/typed"\n' > "$T/bin/fake-type"
# Engine: says hello, waits for the end of the audio, then writes a last word.
cat > "$T/engines/one/engine" <<'S'
#!/usr/bin/env bash
name=$(basename "$(dirname "$0")")
case "$1" in
  check) ;;
  start|stop) echo "$name $1" >> "$T/calls"; [[ "$name $1" != "broken start" ]] ;;
  run) echo $$ > "$T/engine"; echo "$name"; echo " says  ${DICTATE_GREETING:-hello}"; cat > /dev/null; echo " bye " ;;
esac
S
cp "$T/engines/one/engine" "$T/engines/two/engine"; cp "$T/engines/one/engine" "$T/engines/broken/engine"
chmod +x "$T"/bin/* "$T"/engines/*/engine
echo "DICTATE_ENGINE=one" > "$CONFIG"

dictate() { "$HERE/bin/dictate" "$@"; }
until_gone() { for _ in {1..50}; do [[ -e "$T/run/dictate.pid" ]] || return 0; sleep 0.1; done; return 1; }
alive() { kill -0 "$(cat "$T/$1")" 2>/dev/null && echo yes || echo no; }

dictate; sleep 0.6
ok "types while listening, spaces kept" "one says  hello" "$(cat "$T/typed")"
dictate; until_gone
ok "types the remaining words after stopping" "one says  hello bye " "$(cat "$T/typed")"
ok "recorder stopped" no "$(alive recorder)"

: > "$T/typed"; dictate; sleep 0.6
pid=$(cat "$T/run/dictate.pid"); kill -TERM "$pid"; kill -TERM "$pid"; kill -TERM "$pid"; until_gone
ok "repeated stops lose and repeat nothing" "one says  hello bye " "$(cat "$T/typed")"

dictate; sleep 0.6; kill -KILL "$(cat "$T/engine")"; pkill -P "$(cat "$T/engine")" 2>/dev/null; until_gone; sleep 0.3
ok "recorder stops when the engine dies" no "$(alive recorder)"

: > "$T/calls"; dictate --use two > /dev/null
ok "switching starts the new engine, stops the others" "two start broken stop one stop" "$(tr '\n' ' ' < "$T/calls" | sed 's/ $//')"
ok "the choice is saved" "DICTATE_ENGINE=two" "$(cat "$CONFIG")"
dictate --use broken > /dev/null 2>&1
ok "an engine that fails to start is not selected" "DICTATE_ENGINE=two" "$(cat "$CONFIG")"
dictate --use ../one > /dev/null 2>&1
ok "unknown engines are refused" "DICTATE_ENGINE=two" "$(cat "$CONFIG")"
ok "lists engines" "  broken|  one|* two (in use)|" "$(dictate --engines | tr '
' '|')"

echo "DICTATE_GREETING=saved" >> "$CONFIG"
: > "$T/typed"; dictate; sleep 0.6; dictate; until_gone
ok "saved settings reach the engine" "two says  saved bye " "$(cat "$T/typed")"
: > "$T/typed"; DICTATE_GREETING=mine dictate; sleep 0.6; dictate; until_gone
ok "the environment wins over saved settings" "two says  mine bye " "$(cat "$T/typed")"
exit $failed
