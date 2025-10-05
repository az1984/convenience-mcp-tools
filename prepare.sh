#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT/stack.env"
[[ -f "$ROOT/toolchain.env" ]] && source "$ROOT/toolchain.env"

say(){ printf "\033[1;36m[prepare]\033[0m %s\n" "$*"; }

prep_python_app(){
  local svc="$1"
  say "preparing $svc"
  PREPARE_GREENLET_WHEEL="${PREPARE_GREENLET_WHEEL:-1}"   PREPARE_PLAYWRIGHT="${PREPARE_PLAYWRIGHT:-0}"   NPX_BIN="${NPX_BIN:-npx}"   "$ROOT/services/${svc}/appctl.sh" prepare
}

prep_mcpo(){
  case "${MCPO_MODE:-uvx}" in
    uvx) say "MCPO_MODE=uvx (no venv)";;
    venv)
      say "Preparing MCPO venv ${MCPO_VENV:-.venv_mcpo} using ${MCPO_PY:-python3}"
      "$MCPO_PY" -m venv "$ROOT/${MCPO_VENV:-.venv_mcpo}"
      "$ROOT/${MCPO_VENV:-.venv_mcpo}/bin/python" -m pip install -U pip setuptools wheel
      "$ROOT/${MCPO_VENV:-.venv_mcpo}/bin/python" -m pip install mcpo
      ;;
    *) say "Unknown MCPO_MODE=${MCPO_MODE}"; exit 2;;
  esac
}

prewarm_node(){
  if [[ "${PREWARM_NODE:-1}" == "1" ]]; then
    local NPX="${NPX_BIN:-npx}"
    if command -v "$NPX" >/dev/null 2>&1; then
      say "Pre-warming Node MCPs via $NPX"
      "$NPX" -y @modelcontextprotocol/server-filesystem --version >/dev/null 2>&1 || true
      "$NPX" -y @modelcontextprotocol/server-memory --version >/dev/null 2>&1 || true
    else
      say "NPX not found; skipping node prewarm"
    fi
  fi
}

prep_python_app "websearch"
prep_python_app "webfetch"
prep_mcpo
prewarm_node
say "done"
