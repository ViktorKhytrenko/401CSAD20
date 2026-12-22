#!/usr/bin/env bash
# CI-конвеєр для Linux / macOS. Той самий скрипт запускається локально і в GitHub Actions.
# Етапи: venv -> залежності -> статична перевірка -> pytest -> складання dist/ -> димовий запуск.
set -euo pipefail
cd "$(dirname "$0")/.."
export PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1
py="${PYTHON:-python3}"

stage() { printf '\n=== %s ===\n' "$1"; }

stage "1/6 venv"
[ -d .venv ] || "$py" -m venv .venv
vpy=.venv/bin/python
"$vpy" --version

stage "2/6 залежності"
"$vpy" -m pip install --disable-pip-version-check -q -r requirements-dev.txt
"$vpy" -m pytest --version

stage "3/6 статична перевірка (tools/verify.py --static)"
"$vpy" tools/verify.py --static

stage "4/6 тести"
mkdir -p build/reports
"$vpy" -m pytest -v -p no:cacheprovider --junitxml=build/reports/junit.xml

stage "5/6 складання"
"$vpy" tools/make_dist.py

stage "6/6 димовий запуск dist/hello"
out="$(./dist/hello)"
echo "$out"
[ "$out" = "Hello, World!" ] || { echo "ПОМИЛКА: очікувалось 'Hello, World!'" >&2; exit 1; }
echo "CI OK"
