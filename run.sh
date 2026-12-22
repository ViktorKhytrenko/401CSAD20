#!/usr/bin/env bash
# Запуск Hello World у віртуальному середовищі .venv (Linux / macOS / Git Bash).
# Перший запуск створює .venv; наступні — лише використовують його.
# Приклад: ./run.sh --name Viktor
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
py="${PYTHON:-python3}"
if [ ! -d "$here/.venv" ]; then
  echo "[run] створюю віртуальне середовище .venv" >&2
  "$py" -m venv "$here/.venv"
fi
if [ -x "$here/.venv/bin/python" ]; then vpy="$here/.venv/bin/python"; else vpy="$here/.venv/Scripts/python.exe"; fi
PYTHONPATH="$here/src${PYTHONPATH:+:$PYTHONPATH}" exec "$vpy" -m hello_app "$@"
