#!/usr/bin/env bash
# appctl.sh — launcher for a single MCP service (python or node)
# Supports: start | stop | status | logs | prepare | restart

# Be strict, but defer `-u` (nounset) until after we safely source env files.
set -e -o pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

LOG="$DIR/logs"; RUN="$DIR/run"; mkdir -p "$LOG" "$RUN"
ROOT="$(cd "$DIR/../.." && pwd)"

# ----- Safe source helpers -----
safe_source() {
  # Temporarily disable nounset while sourcing arbitrary env files
  set +u
  # shellcheck source=/dev/null
  source "$1"
  set -u
}

say(){ printf "\033[1;35m[%s]\033[0m %s\n" "${APP_NAME:-app}" "$*"; }

# ----- Load env files in correct order, safely -----
# stack.env defines ports like PORT_WEBFETCH/PORT_WEBSEARCH, etc.
if [[ -f "$ROOT/stack.env" ]]; then
  safe_source "$ROOT/stack.env"
fi

# optional global toolchain overrides (Python / pip / npx pins; prep toggles)
if [[ -f "$ROOT/toolchain.env" ]]; then
  safe_source "$ROOT/toolchain.env"
fi

# per-app config (APP_NAME, RUN_MODE, etc.)
if [[ -f "$DIR/app.env" ]]; then
  safe_source "$DIR/app.env"
fi

# Now that env is loaded, enable nounset
set -u

PID="$RUN/app.pid"

# Optional trace: APPCTL_TRACE=1 services/.../appctl.sh prepare
[[ "${APPCTL_TRACE:-0}" == "1" ]] && set -x

ensure_python() {
  [[ "${APP_KIND}" != "python" ]] && return 0

  : "${PYTHON_BIN:=python3}"                      # can be overridden in app.env or toolchain.env
  : "${VENV_DIR:=$DIR/.venv}"
  local PIP_LOG="$LOG/prepare_pip.log"

  say "prepare: creating/using venv $VENV_DIR (python: $PYTHON_BIN)"

  if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    "$PYTHON_BIN" -m venv "$VENV_DIR"
    "$VENV_DIR/bin/python" -m pip install -U pip setuptools wheel >>"$PIP_LOG" 2>&1
  fi

  if [[ "${PREPARE_GREENLET_WHEEL:-1}" == "1" ]]; then
    say "prepare: preinstall greenlet wheel"
    "$VENV_DIR/bin/python" -m pip install --only-binary=:all: "greenlet>=3.0.3,<4" >>"$PIP_LOG" 2>&1 || true
  fi

  if [[ -n "${REQUIREMENTS:-}" ]]; then
    if [[ -n "${CONSTRAINTS:-}" && -f "$DIR/$CONSTRAINTS" ]]; then
      say "prepare: pip -r $REQUIREMENTS -c $CONSTRAINTS"
      "$VENV_DIR/bin/python" -m pip install -r "$DIR/$REQUIREMENTS" -c "$DIR/$CONSTRAINTS" >>"$PIP_LOG" 2>&1
    else
      say "prepare: pip -r $REQUIREMENTS"
      "$VENV_DIR/bin/python" -m pip install -r "$DIR/$REQUIREMENTS" >>"$PIP_LOG" 2>&1
    fi
  fi

  if [[ "${PREPARE_PLAYWRIGHT:-0}" == "1" ]]; then
    say "prepare: playwright install (optional)"
    "$VENV_DIR/bin/python" - <<'PY' || true
try:
  import importlib, sys, subprocess
  if importlib.util.find_spec("playwright"):
    subprocess.run([sys.executable,"-m","playwright","install"], check=False)
except Exception:
  pass
PY
  fi

  if [[ -n "${EXTRA_PIP:-}" ]]; then
    say "prepare: extra pip: ${EXTRA_PIP}"
    $VENV_DIR/bin/python -m pip install $EXTRA_PIP >>"$PIP_LOG" 2>&1
  fi

  say "prepare: venv ready ($( "$VENV_DIR/bin/python" -V 2>/dev/null || echo '?' ))"
  say "prepare: pip log -> $PIP_LOG"
}

start_cmd() {
  case "$APP_KIND" in
    python)
      local VPY="$VENV_DIR/bin/python"
      case "${RUN_MODE:-stdio}" in
        uvicorn)
          : "${UVICORN_APP:?set UVICORN_APP like module:app}"
          : "${UVICORN_HOST:=127.0.0.1}"
          echo "$VPY -m uvicorn ${UVICORN_APP} --host ${UVICORN_HOST} --port ${APP_PORT}"
          ;;
        stdio)
          : "${APP_ENTRY:?path to your script}"
          echo "$VPY ${APP_ENTRY}"
          ;;
        custom)
          : "${CUSTOM_CMD:?set CUSTOM_CMD in app.env}"
          echo "$CUSTOM_CMD"
          ;;
      esac
      ;;
    node)
      : "${NODE_CMD:?set NODE_CMD in app.env}"
      : "${NODE_ARGS:?set NODE_ARGS in app.env}"
      echo "$NODE_CMD $NODE_ARGS"
      ;;
    *)
      echo "Unknown APP_KIND: $APP_KIND" >&2; exit 2 ;;
  esac
}

start() {
  say "invoked: start"
  [[ "${APP_KIND}" == "python" ]] && ensure_python
  local CMD; CMD="$(start_cmd)"
  say "exec: $CMD"
  nohup bash -lc "$CMD" >"$LOG/stdout.log" 2>"$LOG/stderr.log" &
  echo $! > "$PID"
  sleep 0.4
  status
}

stop() {
  say "invoked: stop"
  if [[ -f "$PID" ]] && kill -0 "$(cat "$PID")" 2>/dev/null; then
    say "stopping pid $(cat "$PID")"
    kill "$(cat "$PID")" 2>/dev/null || true
    sleep 0.3
    kill -9 "$(cat "$PID")" 2>/dev/null || true
  fi
  rm -f "$PID"
  say "stopped"
}

status() {
  if [[ -f "$PID" ]] && kill -0 "$(cat "$PID")" 2>/dev/null; then
    say "RUNNING (pid $(cat "$PID")) :${APP_PORT:-n/a}"
  else
    say "STOPPED"
  fi
}

logs() {
  echo "----- ${APP_NAME:-app} stdout -----"; tail -n 80 "$LOG/stdout.log" 2>/dev/null || true
  echo "----- ${APP_NAME:-app} stderr -----"; tail -n 80 "$LOG/stderr.log" 2>/dev/null || true
}

case "${1:-}" in
  start|stop|status|logs) "$1" ;;
  prepare) say "invoked: prepare"; ensure_python ;;
  restart) stop; start ;;
  *) echo "Usage: $0 {start|stop|status|logs|prepare|restart}"; exit 2 ;;
esac
