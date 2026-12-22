#!/usr/bin/env python3
"""Генерує діаграму станів автомата i2c_tx і структурну схему контролера.

Опис графів -- у форматі Graphviz (DOT); рендер утилітою `dot` з OSS CAD Suite.
Результат: docs/img/fsm_tx.png, docs/img/structure.png (+ .dot поруч).
"""
import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IMG = ROOT / "docs" / "img"
OSS = Path(os.environ.get("OSS_CAD", Path.home() / "tools/oss-cad-suite-dl/oss-cad-suite"))
DOT = shutil.which("dot") or str(OSS / "bin" / "dot")
FONT = "Arial"

# стан -> (код, що відбувається на лініях)
STATES = {
    "S_IDLE":  (0, "SCL=1, SDA=1\\nчекає cmd_go"),
    "S_START": (1, "SDA: 1→0 при SCL=1"),
    "S_ADDR":  (2, "7 біт адреси + R/W\\nbitn = 0..7"),
    "S_AACK":  (3, "SDA відпущено,\\nзнімаємо ACK веденого"),
    "S_WRITE": (4, "8 біт wr_byte\\n(MSB першим)"),
    "S_WACK":  (5, "SDA відпущено,\\nзнімаємо ACK веденого"),
    "S_READ":  (6, "SDA відпущено,\\ni2c_rx зсуває біти"),
    "S_MACK":  (7, "майстер: ACK (left≠0)\\nабо NACK (left=0)"),
    "S_STOP":  (8, "SDA: 0→1 при SCL=1\\n→ done"),
}

EDGES = [
    ("S_IDLE", "S_START", "cmd_go"),
    ("S_START", "S_ADDR", "кінець Q3"),
    ("S_ADDR", "S_AACK", "bitn = 7"),
    ("S_AACK", "S_WRITE", "ACK & left≠0 & W\\n/ wr_take"),
    ("S_AACK", "S_READ", "ACK & left≠0 & R"),
    ("S_AACK", "S_STOP", "NACK або left = 0"),
    ("S_WRITE", "S_WACK", "bitn = 7"),
    ("S_WACK", "S_WRITE", "ACK & left≠0\\n/ wr_take"),
    ("S_WACK", "S_STOP", "NACK або left = 0"),
    ("S_READ", "S_MACK", "bitn = 7 / rd_valid"),
    ("S_MACK", "S_READ", "left≠0"),
    ("S_MACK", "S_STOP", "left = 0"),
    ("S_STOP", "S_IDLE", "кінець Q3 / done"),
]


def fsm_dot():
    out = [
        "digraph i2c_tx {",
        f'  graph [rankdir=TB, nodesep=0.5, ranksep=0.45, fontname="{FONT}", dpi=200, pad=0.2];',
        f'  node  [shape=box, style="rounded,filled", fillcolor="#eef4fb", color="#2b5d8a", fontname="{FONT}", fontsize=11];',
        f'  edge  [fontname="{FONT}", fontsize=9, color="#444444", arrowsize=0.7];',
    ]
    for name, (code, what) in STATES.items():
        fill = '#fff3d6' if name in ("S_START", "S_STOP") else ('#e6f2e6' if name == "S_IDLE" else '#eef4fb')
        out.append(f'  {name} [label=<<b>{name}</b> ({code})<br/><font point-size="9">{what.replace(chr(92) + "n", "<br/>")}</font>>, fillcolor="{fill}"];')
    for a, b, lab in EDGES:
        extra = ', constraint=false' if (a, b) in {("S_STOP", "S_IDLE"), ("S_WACK", "S_WRITE"), ("S_MACK", "S_READ")} else ""
        out.append(f'  {a} -> {b} [label="{lab}"{extra}];')
    out.append("  { rank=same; S_WRITE; S_READ; }")
    out.append("  { rank=same; S_WACK; S_MACK; }")
    out.append("}")
    return "\n".join(out)


def structure_dot():
    return f"""digraph structure {{
  graph [rankdir=LR, fontname="{FONT}", dpi=200, pad=0.2, nodesep=0.35, compound=true];
  node  [fontname="{FONT}", fontsize=10, shape=box, style="rounded,filled", fillcolor="#f4f4f4"];
  edge  [fontname="{FONT}", fontsize=8, arrowsize=0.6];
  user [label="Користувацька\\nлогіка\\n(CPU / тестбенч)", fillcolor="#e6f2e6"];
  subgraph cluster_top {{
    label="i2c_master"; fontsize=11; style="rounded"; color="#2b5d8a";
    tx  [label="i2c_tx\\nдільник SCL (QL/QH)\\nFSM протоколу\\nзсув адреси й даних", fillcolor="#eef4fb"];
    rx  [label="i2c_rx\\nсинхронізатори 2FF\\nприйом байта\\nбіт ACK", fillcolor="#eef4fb"];
    buf [label="відкритий стік\\nlow ? 0 : Z", shape=box, fillcolor="#fff3d6"];
  }}
  bus [label="шина I2C\\nSCL, SDA\\n+ pull-up", shape=box, fillcolor="#fde8e8"];
  user -> tx [label="cmd_go, cmd_addr,\\ncmd_read, cmd_len,\\nwr_byte"];
  tx -> user [label="wr_take, busy,\\ndone, nack"];
  rx -> user [label="rd_byte,\\nrd_valid"];
  tx -> buf [label="scl_low,\\nsda_low"];
  buf -> bus [dir=both];
  bus -> rx [label="SCL, SDA"];
  rx -> tx [label="scl_s, sda_s,\\nack_bit"];
  tx -> rx [label="rx_begin, rx_strobe,\\nrx_data_bit"];
}}"""


def render(name, text):
    IMG.mkdir(parents=True, exist_ok=True)
    src = IMG / f"{name}.dot"
    src.write_text(text, encoding="utf-8")
    subprocess.run([DOT, "-Tpng", str(src), "-o", str(IMG / f"{name}.png")], check=True)
    print("->", IMG / f"{name}.png")


if __name__ == "__main__":
    render("fsm_tx", fsm_dot())
    render("structure", structure_dot())
