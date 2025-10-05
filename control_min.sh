#!/usr/bin/env bash
set -euo pipefail
echo "[min] argv0=$0 argv1=${1-<none>}"
case "${1-}" in
  ping) echo "pong";;
  doctor) echo "doctor OK";;
  *) echo "usage: $0 {ping|doctor}"; exit 2;;
esac
