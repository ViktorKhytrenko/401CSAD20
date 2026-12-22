#!/usr/bin/env bash
# Функціональна симуляція I2C Master в Icarus Verilog.
#   run/simulate.sh                    -- три конфігурації (див. CONFIGS)
#   run/simulate.sh 12000000:400000    -- лише вказана пара CLK_HZ:SCL_HZ
# Логи -> docs/sim_<clk>M_<scl>k.log, часові діаграми -> build/i2c_<clk>M_<scl>k.vcd
set -euo pipefail
OSS="${OSS_CAD:-$HOME/tools/oss-cad-suite-dl/oss-cad-suite}"
[ -d "$OSS/bin" ] && export PATH="$OSS/bin:$PATH"
cd "$(dirname "$0")/.."
mkdir -p build docs
CONFIGS=("${@:-12000000:100000 12000000:400000 48000000:400000}")
SRC="hdl/i2c_rx.v hdl/i2c_tx.v hdl/i2c_master.v sim/i2c_slave_bfm.v sim/i2c_master_tb.v"
status=0
for cfg in ${CONFIGS[@]}; do
  clk=${cfg%%:*}; scl=${cfg##*:}
  tag="$((clk / 1000000))M_$((scl / 1000))k"
  iverilog -g2005 -Wall -Wno-timescale -s i2c_master_tb \
           -P i2c_master_tb.CLK_HZ=$clk -P i2c_master_tb.SCL_HZ=$scl \
           -o build/tb_$tag.vvp $SRC
  vvp -n build/tb_$tag.vvp +vcd=build/i2c_$tag.vcd | grep -v '^VCD info' | tee docs/sim_$tag.log
  grep -q 'РЕЗУЛЬТАТ: PASS' docs/sim_$tag.log || status=1
  echo
done
exit $status
