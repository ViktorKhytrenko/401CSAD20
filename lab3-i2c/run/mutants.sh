#!/usr/bin/env bash
# Перевірка "чутливості" тестбенча: у копію RTL вносимо навмисну помилку
# (мутант) і переконуємося, що тестбенч видає FAIL. Лог -> docs/mutants.log
set -uo pipefail
OSS="${OSS_CAD:-$HOME/tools/oss-cad-suite-dl/oss-cad-suite}"
[ -d "$OSS/bin" ] && export PATH="$OSS/bin:$PATH"
cd "$(dirname "$0")/.."
W=build/mut; mkdir -p "$W"
# формат: опис|файл|sed-вираз
MUTANTS=(
 "майстер завжди відповідає ACK (немає NACK на останньому байті)|hdl/i2c_tx.v|s/sda_low <= (left != 4'd0);/sda_low <= 1'b1;/"
 "NACK від веденого ігнорується|hdl/i2c_tx.v|s/if (ack_in) begin/if (1'b0) begin/"
 "приймач зсуває біти в інший бік (LSB first)|hdl/i2c_rx.v|s/shreg <= {shreg\[5:0\], sda_sync};/shreg <= {sda_sync, shreg[6:1]};/"
 "немає підтримки clock stretching|hdl/i2c_tx.v|s/wire stretch   = clocked/wire stretch   = 1'b0 \&\& clocked/"
 "передавач інвертує біти адреси/даних|hdl/i2c_tx.v|s/sda_low <= ~shreg\[7\];/sda_low <= shreg[7];/"
 "симетричний SCL (LOW_PCT = 50)|hdl/i2c_tx.v|s/LOW_PCT = 56/LOW_PCT = 50/"
)
: > docs/mutants.log
for m in "${MUTANTS[@]}"; do
  IFS='|' read -r what file expr <<< "$m"
  cp hdl/*.v "$W/"
  sed "$expr" "$file" > "$W/$(basename "$file")"
  if cmp -s "$file" "$W/$(basename "$file")"; then res="мутацію не застосовано"; else
    iverilog -g2005 -s i2c_master_tb -P i2c_master_tb.CLK_HZ=48000000 -P i2c_master_tb.SCL_HZ=400000 \
             -o "$W/t.vvp" "$W"/i2c_rx.v "$W"/i2c_tx.v "$W"/i2c_master.v sim/i2c_slave_bfm.v sim/i2c_master_tb.v
    res=$(vvp -n "$W/t.vvp" | grep -E 'помилок|РЕЗУЛЬТАТ' | tr '\n' ' ')
  fi
  printf '%s -> %s\n' "$what" "$res" | tee -a docs/mutants.log
done
