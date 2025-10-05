#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
LOG="$ROOT/logs"; RUN="$ROOT/run"; CFG="$ROOT/config"
mkdir -p "$LOG" "$RUN"
source "$ROOT/stack.env"

start() {
  "$ROOT/services/websearch/appctl.sh"  start &
  "$ROOT/services/webfetch/appctl.sh"   start &
  "$ROOT/services/filesystem/appctl.sh" start &
  "$ROOT/services/memory/appctl.sh"     start &
  if [[ -x "$ROOT/services/canvas_vault/appctl.sh" ]]; then
    "$ROOT/services/canvas_vault/appctl.sh" start &
  fi
  sleep 1
  "$ROOT/mcpo/mcpoctl.sh" start
}

stop() {
  "$ROOT/mcpo/mcpoctl.sh" stop || true
  "$ROOT/services/websearch/appctl.sh"  stop || true
  "$ROOT/services/webfetch/appctl.sh"   stop || true
  "$ROOT/services/filesystem/appctl.sh" stop || true
  "$ROOT/services/memory/appctl.sh"     stop || true
  [[ -x "$ROOT/services/canvas_vault/appctl.sh" ]] && "$ROOT/services/canvas_vault/appctl.sh" stop || true
}

status() {
  "$ROOT/services/websearch/appctl.sh"  status
  "$ROOT/services/webfetch/appctl.sh"   status
  "$ROOT/services/filesystem/appctl.sh" status
  "$ROOT/services/memory/appctl.sh"     status
  [[ -x "$ROOT/services/canvas_vault/appctl.sh" ]] && "$ROOT/services/canvas_vault/appctl.sh" status
  "$ROOT/mcpo/mcpoctl.sh" status
}

logs() {
  "$ROOT/services/websearch/appctl.sh"  logs
  "$ROOT/services/webfetch/appctl.sh"   logs
  "$ROOT/services/filesystem/appctl.sh" logs
  "$ROOT/services/memory/appctl.sh"     logs
  [[ -x "$ROOT/services/canvas_vault/appctl.sh" ]] && "$ROOT/services/canvas_vault/appctl.sh" logs
  "$ROOT/mcpo/mcpoctl.sh" logs
}

case "${1:-}" in
  start|stop|status|logs) "$1" ;;
  restart) stop; start ;;
  *) echo "Usage: $0 {start|stop|status|logs|restart}"; exit 2 ;;
esac
