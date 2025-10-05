#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

LOG="$DIR/logs"; RUN="$DIR/run"
mkdir -p "$LOG" "$RUN"
ROOT="$(cd "$DIR/../.." && pwd)"
source "$ROOT/stack.env"
[[ -f "$ROOT/toolchain.env" ]] && source "$ROOT/toolchain.env"
source "$DIR/app.env"

PID="$RUN/app.pid"

ensure_python() {
  [[ "${APP_KIND}" != "python" ]] && return 0
  : "${PYTHON_BIN:=python3}"
  : "${VENV_DIR:=$DIR/.venv}"
  if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    "$PYTHON_BIN" -m venv "$VENV_DIR"
    "$VENV_DIR/bin/python" -m pip install -U pip setuptools wheel
  fi
  if [[ "${PREPARE_GREENLET_WHEEL:-0}" == "1" ]]; then
    "$VENV_DIR/bin/python" -m pip install --only-binary=:all: "greenlet>=3.0.3,<4" || true
  fi
  if [[ -n "${REQUIREMENTS:-}" ]]; then
    if [[ -n "${CONSTRAINTS:-}" && -f "$DIR/$CONSTRAINTS" ]]; then
      "$VENV_DIR/bin/python" -m pip install -r "$DIR/$REQUIREMENTS" -c "$DIR/$CONSTRAINTS"
    else
      "$VENV_DIR/bin/python" -m pip install -r "$DIR/$REQUIREMENTS"
    fi
  fi
  if [[ "${PREPARE_PLAYWRIGHT:-0}" == "1" ]]; then
    "$VENV_DIR/bin/python" - <<'PY'
try:
  import importlib, sys, subprocess
  if importlib.util.find_spec("playwright"):
    subprocess.run([sys.executable,"-m","playwright","install"], check=False)
except Exception:
  pass
PY
  fi
  if [[ -n "${EXTRA_PIP:-}" ]]; then
    $VENV_DIR/bin/python -m pip install $EXTRA_PIP
  fi
}

start_cmd() {
  case "$APP_KIND" in
    python)
      VPY="$VENV_DIR/bin/python"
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
  ensure_python
  CMD="$(start_cmd)"
  nohup bash -lc "$CMD" >"$LOG/stdout.log" 2>"$LOG/stderr.log" &
  echo $! > "$PID"
  sleep 0.4
  status
}

stop() { [[ -f "$PID" ]] && kill "$(cat "$PID")" 2>/dev/null || true; rm -f "$PID"; echo "${APP_NAME} STOPPED"; }
status(){ [[ -f "$PID" ]] && kill -0 "$(cat "$PID")" 2>/dev/null && echo "${APP_NAME} RUNNING (pid $(cat "$PID")) :$APP_PORT" || echo "${APP_NAME} STOPPED"; }
logs(){ echo "--- ${APP_NAME} stdout ---"; tail -n 80 "$LOG/stdout.log" 2>/dev/null || true; echo "--- ${APP_NAME} stderr ---"; tail -n 80 "$LOG/stderr.log" 2>/dev/null || true; }

case "${1:-}" in
  start|stop|status|logs) "$1" ;;
  prepare) ensure_python ;;
  restart) stop; start ;;
  *) echo "Usage: $0 {start|stop|status|logs|prepare|restart}"; exit 2 ;;
esac
