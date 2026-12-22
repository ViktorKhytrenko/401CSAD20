# Лабораторна робота №3 — контролер I2C Master (Verilog)

Варіант 20 (КІ-401): протокол **I2C**, режим **Master**, мова **Verilog**.
Системний такт 12 МГц, частота SCL задається параметром (`SCL_HZ`: 100 кГц або 400 кГц).

| Каталог | Вміст |
|---|---|
| `hdl/` | `i2c_tx.v` — дільник SCL і автомат протоколу; `i2c_rx.v` — синхронізатори та прийом байтів/ACK; `i2c_master.v` — верхній модуль з виходами відкритого стоку |
| `sim/` | `i2c_master_tb.v` — самоперевірний тестбенч; `i2c_slave_bfm.v` — модель веденого з регістрами і clock stretching; `i2c_master.gtkw` — сесія GTKWave |
| `run/` | `simulate.sh`, `lint.sh`, `mutants.sh`, `implement.sh` |
| `py/` | `draw_fsm.py` — діаграми (Graphviz), `plot_waves.py` — осцилограми з VCD |
| `constr/` | призначення виводів для iCE40UP5K-SG48 і iCE40LP8K-CM81 |
| `docs/` | логи симуляції, звіти синтезу/трасування, рисунки |

## Як запустити

Потрібен [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (iverilog, yosys, nextpnr, gtkwave)
і Python 3 з matplotlib.

```bash
run/lint.sh                 # Verilator, усі попередження
run/simulate.sh             # 12 МГц/100 кГц, 12 МГц/400 кГц, 48 МГц/400 кГц -> РЕЗУЛЬТАТ: PASS
gtkwave sim/i2c_master.gtkw # перегляд часових діаграм
python3 py/plot_waves.py    # PNG-осцилограми в docs/img/
run/implement.sh            # синтез і часовий аналіз для iCE40 (звіти в docs/)
```

## Інтерфейс модуля `i2c_master`

Одна команда (`cmd_go`) = одна транзакція: `START → адреса+R/W → ACK → cmd_len байтів → STOP`.
`cmd_len = 0` — лише перевірка присутності пристрою. Під час запису модуль забирає
байти з `wr_byte` (імпульс `wr_take`), під час читання видає `rd_byte` з імпульсом `rd_valid`
і відповідає ACK на всі байти, крім останнього (NACK). Якщо ведений не підтвердив адресу
або байт — транзакція завершується STOP, а прапорець `nack` = 1.
