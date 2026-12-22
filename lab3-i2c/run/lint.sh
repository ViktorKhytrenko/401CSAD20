#!/usr/bin/env bash
# Статична перевірка RTL у Verilator (усі попередження увімкнено).
set -euo pipefail
OSS="${OSS_CAD:-$HOME/tools/oss-cad-suite-dl/oss-cad-suite}"
[ -d "$OSS/bin" ] && export PATH="$OSS/bin:$PATH"
cd "$(dirname "$0")/.."
verilator --lint-only -Wall --top-module i2c_master hdl/i2c_rx.v hdl/i2c_tx.v hdl/i2c_master.v 2>&1 | tee docs/lint.log
echo "Verilator lint: зауважень немає" | tee -a docs/lint.log
