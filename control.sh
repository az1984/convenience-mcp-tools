#!/usr/bin/env bash
# Portable MCP Stack orchestrator
# Usage: ./control.sh {prepare|up|down|restart|status|logs|doctor|relocate|render}
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
STATE_DIR="$ROOT/.state"
LOG_DIR="$ROOT/mcpo/logs"
RUN_DIR="$ROOT/mcpo/run"
CONF="$RUN_DIR/mcpo.runtime.json"
mkdir -p "$STATE_DIR" "$LOG_DIR" "$RUN_DIR" || true

# --- tiny logger helpers ---
log(){ printf '[control] %s\n' "$*"; }
die(){ echo "ERR: $*" >&2; exit 1; }

# --- config loading (repo .env, then machine override) ---
load_env() {
  [[ -f "$ROOT/.env" ]] && source "$ROOT/.env"
  [[ -f "$ROOT/.machine.env" ]] && source "$ROOT/.machine.env"
}
load_env

# --- defaults (override via .env / .machine.env / shell env) ---
PORT="${PORT:-8010}"
FS_BASE="${FS_BASE:-$HOME/tools/GenAI_Filesystem}"
PYTHON_BIN="${PYTHON_BIN:-python3}"   # python used to create venvs
NPX_BIN="${NPX_BIN:-npx}"
MCPO_BIN="${MCPO_BIN:-uvx mcpo}"      # or set to "mcpo" if you installed it

PY_SERVICES=("webfetch" "websearch")  # python MCPs we manage here

check_cmd(){ command -v "$1" >/dev/null 2>&1 || die "Missing command: $1"; }

doctor() {
  log "doctor: checking prerequisites"
  check_cmd "$PYTHON_BIN"
  check_cmd "$NPX_BIN"
  command -v uvx >/dev/null 2>&1 || [[ "$MCPO_BIN" != uvx* ]] || die "uvx not found (install Astral uv or set MCPO_BIN=mcpo)"
  log "python: $($PYTHON_BIN --version 2>&1)"
  log "npx:    $($NPX_BIN --version 2>/dev/null || echo 'ok')"
  if [[ "$MCPO_BIN" == uvx* ]]; then log "uvx:    $(uvx --version 2>&1)"; fi

  for d in "$FS_BASE/ro" "$FS_BASE/staging" "$FS_BASE/dropbox"; do
    if [[ ! -d "$d" ]]; then log "creating $d"; mkdir -p "$d"; fi
  done

  for svc in "${PY_SERVICES[@]}"; do
    [[ -x "$ROOT/services/$svc/.venv/bin/python" ]] || log "venv missing for $svc (will create on prepare)"
  done
  log "doctor: OK"
}

prepare_service() {
  local svc="$1"
  local venv="$ROOT/services/$svc/.venv"
  log "prepare: $svc -> $venv"
  rm -rf "$venv"
  "$PYTHON_BIN" -m venv "$venv"
  "$venv/bin/python" -m pip install -U pip >/dev/null
  # minimal deps for FastMCP stdio servers
  "$venv/bin/python" -m pip install mcp requests beautifulsoup4 lxml >/dev/null
  log "prepare: $svc done"
}

render() {
  log "render mcpo config -> $CONF"
  mkdir -p "$(dirname "$CONF")"
  # Absolute paths for python services
  local WF_PY="$ROOT/services/python/webfetch.py"
  local WS_PY="$ROOT/services/python/websearch.py"
  local WF_BIN="$ROOT/services/webfetch/.venv/bin/python"
  local WS_BIN="$ROOT/services/websearch/.venv/bin/python"

  # npx-backed servers (filesystem, memory)
  local FS_RO="$FS_BASE/ro"
  local FS_ST="$FS_BASE/staging"
  local FS_DR="$FS_BASE/dropbox"

  cat >"$CONF" <<JSON
{
  "mcpServers": {
    "webfetch": {
      "type": "stdio",
      "command": "$WF_BIN",
      "args": ["$WF_PY"]
    },
    "websearch": {
      "type": "stdio",
      "command": "$WS_BIN",
      "args": ["$WS_PY"]
    },
    "filesystem": {
      "type": "stdio",
      "command": "$NPX_BIN",
      "args": ["-y", "@modelcontextprotocol/server-filesystem", "$FS_RO", "$FS_ST", "$FS_DR"]
    },
    "memory": {
      "type": "stdio",
      "command": "$NPX_BIN",
      "args": ["-y", "@modelcontextprotocol/server-memory"]
    }
  }
}
JSON

  # quick sanity
  "$PYTHON_BIN" - <<'PY' "$CONF"
import json,sys; 
p=sys.argv[1]; j=json.load(open(p))
for name,cfg in j.get("mcpServers",{}).items():
    assert isinstance(cfg.get("command"), (str,)), f"{name}.command must be string"
    if "args" in cfg: assert isinstance(cfg["args"], list), f"{name}.args must be list"
print("OK")
PY
}

prepare_all() {
  doctor
  for svc in "${PY_SERVICES[@]}"; do prepare_service "$svc"; done
  render
  echo "$ROOT" > "$STATE_DIR/ROOT"
  log "prepare: complete"
}

up() {
  doctor
  # free the port if taken
  lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t | xargs -r kill || true
  log "starting MCPO on :$PORT"
  nohup bash -lc "$MCPO_BIN --port \"$PORT\" --config \"$CONF\"" \
    > "$LOG_DIR/mcpo.out" 2> "$LOG_DIR/mcpo.err" & echo $! > "$RUN_DIR/mcpo.pid"
  sleep 1
  status
  if curl -sfI "http://127.0.0.1:$PORT/docs" >/dev/null; then
    log "http ok: /docs"
  else
    log "warn: /docs not ready yet (check ./control.sh logs)"
  fi
}

down() {
  log "stopping MCPO"
  if [[ -f "$RUN_DIR/mcpo.pid" ]] && kill -0 "$(cat "$RUN_DIR/mcpo.pid")" 2>/dev/null; then
    kill "$(cat "$RUN_DIR/mcpo.pid")" 2>/dev/null || true
    sleep 0.5
    kill -9 "$(cat "$RUN_DIR/mcpo.pid")" 2>/dev/null || true
  fi
  rm -f "$RUN_DIR/mcpo.pid"
  lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t | xargs -r kill || true
  log "stopped"
}

status() {
  if [[ -f "$RUN_DIR/mcpo.pid" ]] && kill -0 "$(cat "$RUN_DIR/mcpo.pid")" 2>/dev/null; then
    echo "mcpo RUNNING (pid $(cat "$RUN_DIR/mcpo.pid")) :$PORT"
  else
    echo "mcpo STOPPED"
  fi
}

logs() {
  echo "--- mcpo.out ---"; tail -n 120 "$LOG_DIR/mcpo.out" 2>/dev/null || true
  echo "--- mcpo.err ---"; tail -n 120 "$LOG_DIR/mcpo.err" 2>/dev/null || true
}

relocate() {
  local prev=""
  [[ -f "$STATE_DIR/ROOT" ]] && prev="$(cat "$STATE_DIR/ROOT")" || true
  if [[ "${prev:-}" != "$ROOT" ]]; then
    log "detected repo move: old='${prev:-<none>}' new='$ROOT' -> re-prepare"
    prepare_all
  else
    log "no move detected; re-rendering config"
    render
  fi
}

restart(){ down; up; }

case "${1:-}" in
  prepare)  prepare_all ;;
  up)       up ;;
  down)     down ;;
  restart)  restart ;;
  status)   status ;;
  logs)     logs ;;
  doctor)   doctor ;;
  relocate) relocate ;;
  render)   render ;;
  *) echo "Usage: $0 {prepare|up|down|restart|status|logs|doctor|relocate|render}" ; exit 2 ;;
esac
