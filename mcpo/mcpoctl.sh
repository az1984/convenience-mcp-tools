#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/.." && pwd)"
LOG="$DIR/logs"; RUN="$DIR/run"; CFG="$ROOT/config"
mkdir -p "$LOG" "$RUN"
source "$ROOT/stack.env"
[[ -f "$DIR/mcpo.env" ]] && source "$DIR/mcpo.env"

PID="$RUN/mcpo.pid"

config_path() {
  case "${MCPO_CONFIG:-sse}" in
    sse) echo "$CFG/mcpo.config.sse.json" ;;
    stdio) echo "$CFG/mcpo.config.stdio.json" ;;
    *) echo "$CFG/mcpo.config.sse.json" ;;
  esac
}

render() {
  python3 - <<'PY'
import os, json
root = os.path.abspath(os.getcwd())
src = "config/mcpo.config.stdio.json"
dst = "mcpo/run/mcpo.runtime.json"
with open(src) as f:
    data = json.load(f)

def walk(x):
    if isinstance(x, dict): return {k: walk(v) for k,v in x.items()}
    if isinstance(x, list): return [walk(v) for v in x]
    if isinstance(x, str):  return x.replace("$ROOT", root)
    return x

out = walk(data)
os.makedirs(os.path.dirname(dst), exist_ok=True)
with open(dst, "w") as f:
    json.dump(out, f, indent=2)
print("rendered", dst)
PY
}

render_mcpo_config() {
  # Usage: render_mcpo_config <input_json> <output_json>
  local IN="$1"; local OUT="$2"
  /usr/bin/env python3 - <<'PY' "$IN" "$OUT"
import os, sys, json, re
inp, outp = sys.argv[1], sys.argv[2]
data = json.load(open(inp))

# Expand $VAR or ${VAR} from the environment inside all string fields.
pat = re.compile(r'\$(\w+)|\$\{(\w+)\}')
def sub_env(s: str) -> str:
    def repl(m):
        var = m.group(1) or m.group(2)
        return os.environ.get(var, m.group(0))
    return pat.sub(repl, s)

def walk(x):
    if isinstance(x, dict): return {k: walk(v) for k, v in x.items()}
    if isinstance(x, list): return [walk(v) for v in x]
    if isinstance(x, str):  return sub_env(x)
    return x

json.dump(walk(data), open(outp, "w"), indent=2)
PY
}

start() {
  local CONF_TPL="$(config_path)"
  local CONF_RT="$RUN/mcpo.runtime.json"

  # 1) Expand $FS_BASE (and any other $VARS) inside the JSON
  render_mcpo_config "$CONF_TPL" "$CONF_RT"

  # 2) Run MCPO from the project ROOT so relative ./services/... paths resolve
  echo "[mcpo] starting on :$PORT_MCPO using $MCPO_CMD with $(basename "$CONF_RT")"
  nohup bash -lc "cd \"$ROOT\" && $MCPO_CMD --port \"$PORT_MCPO\" --config \"$CONF_RT\"" \
    >"$LOG/mcpo.out" 2>"$LOG/mcpo.err" &
  echo $! > "$PID"
  sleep 0.5
  render
  nohup bash -lc "cd \"$PWD\" && uvx mcpo --port \"$PORT_MCPO\" --config mcpo/run/mcpo.runtime.json" >"$LOG/mcpo.out" 2>"$LOG/mcpo.err" &
  status
}

stop() {
  if [[ -f "$PID" ]] && kill -0 "$(cat "$PID")" 2>/dev/null; then
    kill "$(cat "$PID")" 2>/dev/null || true
    sleep 0.4
    kill -9 "$(cat "$PID")" 2>/dev/null || true
  fi
  rm -f "$PID"
  echo "mcpo STOPPED"
}

status() {
  if [[ -f "$PID" ]] && kill -0 "$(cat "$PID")" 2>/dev/null; then
    echo "mcpo RUNNING (pid $(cat "$PID")) :$PORT_MCPO"
  else
    echo "mcpo STOPPED"
  fi
}

logs() {
  echo "--- mcpo.out ---"; tail -n 80 "$LOG/mcpo.out" 2>/dev/null || true
  echo "--- mcpo.err ---"; tail -n 80 "$LOG/mcpo.err" 2>/dev/null || true
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  status) status ;;
  logs) logs ;;
  restart) stop; start ;;
  render) render ;;   # <— add this line
  *) echo "Usage: $0 {start|stop|status|logs|restart|render}" ; exit 2 ;;
esac
