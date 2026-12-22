#!/usr/bin/env python3
"""Часові діаграми I2C Master з VCD-файлів симуляції -> PNG у docs/img/.

Скрипт не залежить від GTKWave: сам розбирає VCD, будує цифрові та шинні
сигнали і додатково декодує кадри I2C (START, адреса, байти, ACK/NACK, STOP),
щоб підписати їх над лінією SDA. Ділянки, де SDA або SCL тягне вниз ведений,
зафарбовано іншим кольором -- видно, хто зараз керує лінією.

Запуск (після run/simulate.sh):
    python py/plot_waves.py
"""
from bisect import bisect_right
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
IMG = ROOT / "docs" / "img"
TB = "i2c_master_tb"
STATE_NAMES = ["IDLE", "START", "ADDR", "AACK", "WRITE", "WACK", "READ", "MACK", "STOP"]

C_MASTER = "#1f5f9e"     # лінію тягне майстер / звичайний сигнал
C_SLAVE = "#c0392b"      # лінію тягне ведений
C_BUS = "#f2f2f2"


# ----------------------------------------------------------------- VCD
class Vcd:
    """Мінімальний розбір VCD: для кожного сигналу -- відсортовані зміни."""

    def __init__(self, path):
        self.unit_ns = 1.0
        self.names = {}            # повне ім'я -> ідентифікатор
        self.changes = {}          # ідентифікатор -> ([час нс], [значення])
        scope, in_ts = [], False
        with open(path) as f:
            tokens_header = True
            t = 0.0
            for raw in f:
                line = raw.strip()
                if not line:
                    continue
                if tokens_header:
                    if line.startswith("$timescale"):
                        in_ts = True
                        rest = line[len("$timescale"):].replace("$end", "").strip()
                        if rest:
                            self.unit_ns = self._unit(rest); in_ts = False
                    elif in_ts:
                        if line != "$end":
                            self.unit_ns = self._unit(line)
                        in_ts = False
                    elif line.startswith("$scope"):
                        scope.append(line.split()[2])
                    elif line.startswith("$upscope"):
                        scope.pop()
                    elif line.startswith("$var"):
                        p = line.split()
                        self.names.setdefault(".".join(scope + [p[4]]), p[3])
                    elif line.startswith("$enddefinitions"):
                        tokens_header = False
                    continue
                c = line[0]
                if c == "#":
                    t = int(line[1:]) * self.unit_ns
                elif c in "bBrR":
                    val, ident = line[1:].split()
                    self._add(ident, t, val)
                elif c in "01xXzZ":
                    self._add(line[1:], t, c)

    @staticmethod
    def _unit(s):
        s = s.replace(" ", "")
        num = "".join(ch for ch in s if ch.isdigit()) or "1"
        unit = s[len(num):]
        return int(num) * {"s": 1e9, "ms": 1e6, "us": 1e3, "ns": 1.0, "ps": 1e-3, "fs": 1e-6}[unit]

    def _add(self, ident, t, v):
        ts, vs = self.changes.setdefault(ident, ([], []))
        if ts and ts[-1] == t:
            vs[-1] = v
        else:
            ts.append(t); vs.append(v)

    def sig(self, name):
        return self.changes[self.names[f"{TB}.{name}"]]

    def at(self, name, t):
        ts, vs = self.sig(name)
        i = bisect_right(ts, t) - 1
        return vs[i] if i >= 0 else "x"

    def edges(self, name, rising=True):
        ts, vs = self.sig(name)
        want = "1" if rising else "0"
        return [t for i, (t, v) in enumerate(zip(ts, vs)) if v == want and i > 0 and vs[i - 1] != want]

    def window(self, name, t0, t1):
        """Список відрізків (початок, кінець, значення) у межах [t0, t1]."""
        ts, vs = self.sig(name)
        i = max(bisect_right(ts, t0) - 1, 0)
        out = []
        while i < len(ts) and ts[i] <= t1:
            a = max(ts[i], t0)
            b = min(ts[i + 1], t1) if i + 1 < len(ts) else t1
            if b > a:
                out.append((a, b, vs[i]))
            i += 1
        return out


def as_int(v):
    try:
        return int(v, 2)
    except ValueError:
        return None


# ----------------------------------------------------------------- декодер I2C
def decode_i2c(vcd, t0, t1):
    """Повертає список подій (час, текст) і полів (початок, кінець, текст)."""
    sda_ts, sda_vs = vcd.sig("sda")
    events, fields = [], []
    bits, bit_t = [], []
    for i in range(1, len(sda_ts)):
        t = sda_ts[i]
        if not (t0 <= t <= t1) or vcd.at("scl", t) != "1":
            continue
        if sda_vs[i - 1] == "1" and sda_vs[i] == "0":
            events.append((t, "S")); bits, bit_t = [], []
        elif sda_vs[i - 1] == "0" and sda_vs[i] == "1":
            events.append((t, "P"))
    starts = [t for t, e in events if e == "S"]
    byte_no, prev = 0, t0
    for t in vcd.edges("scl", True):
        if not (t0 <= t <= t1):
            continue
        if any(prev < st < t for st in starts):      # новий кадр після START
            bits, bit_t, byte_no = [], [], 0
        prev = t
        bits.append(1 if vcd.at("sda", t + 1) == "1" else 0)
        bit_t.append(t)
        if len(bits) == 9:
            val = int("".join(map(str, bits[:8])), 2)
            ack = "A" if bits[8] == 0 else "N"
            if byte_no == 0:
                txt = f"0x{val >> 1:02X} {'R' if val & 1 else 'W'}"
            else:
                txt = f"0x{val:02X}"
            fields.append((bit_t[0], bit_t[7], txt))
            events.append((bit_t[8], ack))
            bits, bit_t = [], []
            byte_no += 1
    return events, fields


# ----------------------------------------------------------------- малювання
def draw_bit(ax, segs, y, color=C_MASTER, h=0.7):
    xs, ys = [], []
    for a, b, v in segs:
        lv = y + (h if v == "1" else 0.0) if v in "01" else y + h / 2
        xs += [a, b]; ys += [lv, lv]
    ax.plot(xs, ys, color=color, lw=1.2, drawstyle="default")


def draw_bus(ax, segs, y, fmt, h=0.7, fs=7, min_w=0.0):
    for a, b, v in segs:
        ax.fill([a, b, b, a], [y, y, y + h, y + h], color=C_BUS, ec="#666666", lw=0.6)
        txt = fmt(v)
        if txt is not None and (b - a) > min_w:
            ax.text((a + b) / 2, y + h / 2, txt, ha="center", va="center", fontsize=fs, clip_on=True)


def hexfmt(v):
    n = as_int(v)
    return "x" if n is None else f"{n:02X}"


def statefmt(v):
    n = as_int(v)
    return STATE_NAMES[n] if n is not None and n < len(STATE_NAMES) else "?"


def plot(vcd, t0, t1, rows, title, out, annotate=True, width=13.0, unit="us"):
    """rows: список (підпис, тип, параметр). Тип: bit | bus | state | line."""
    k = 1e-3 if unit == "us" else 1.0
    n = len(rows)
    fig, ax = plt.subplots(figsize=(width, 0.55 * n + 1.3))
    for i, (label, kind, arg) in enumerate(rows):
        y = (n - 1 - i) * 1.0
        if kind == "bit":
            segs = [(a * k, b * k, v) for a, b, v in vcd.window(arg, t0, t1)]
            draw_bit(ax, segs, y)
        elif kind in ("bus", "state"):
            segs = [(a * k, b * k, v) for a, b, v in vcd.window(arg, t0, t1)]
            draw_bus(ax, segs, y, statefmt if kind == "state" else hexfmt,
                     min_w=(t1 - t0) * k * (0.025 if kind == "state" else 0.012))
        elif kind == "line":
            line, owners = arg
            segs = [(a * k, b * k, v) for a, b, v in vcd.window(line, t0, t1)]
            draw_bit(ax, segs, y)
            for who in owners:
                for a, b, v in vcd.window(who, t0, t1):
                    if v == "1":
                        ax.plot([a * k, b * k], [y, y], color=C_SLAVE, lw=3.2, solid_capstyle="butt")
        ax.text(t0 * k - (t1 - t0) * k * 0.01, y + 0.35, label, ha="right", va="center", fontsize=9,
                family="monospace")
    if annotate:
        events, fields = decode_i2c(vcd, t0, t1)
        ytop = n * 1.0 - 0.1
        for a, b, txt in fields:
            ax.annotate("", xy=(a * k, ytop), xytext=(b * k, ytop),
                        arrowprops=dict(arrowstyle="<->", lw=0.7, color="#555555"))
            ax.text((a + b) / 2 * k, ytop + 0.12, txt, ha="center", va="bottom", fontsize=8, weight="bold")
        for t, e in events:
            col = {"S": "#2e7d32", "P": "#2e7d32", "A": "#1f5f9e", "N": C_SLAVE}[e]
            ax.text(t * k, ytop + 0.12, e, ha="center", va="bottom", fontsize=8, color=col, weight="bold")
            if e in "SP":
                ax.axvline(t * k, color=col, lw=0.6, ls="--", alpha=0.6)
    ax.set_xlim(t0 * k, t1 * k)
    ax.set_ylim(-0.4, n + 0.55)
    ax.set_yticks([])
    for s in ("left", "right", "top"):
        ax.spines[s].set_visible(False)
    ax.set_xlabel("час, мкс" if unit == "us" else "час, нс")
    ax.grid(axis="x", color="#dddddd", lw=0.5)
    ax.set_title(title, fontsize=11, loc="left")
    fig.text(0.99, 0.01, "червоним -- лінію тягне до 0 ведений", ha="right", fontsize=7, color=C_SLAVE)
    fig.subplots_adjust(left=0.12, right=0.99, top=0.9, bottom=0.12)
    IMG.mkdir(parents=True, exist_ok=True)
    fig.savefig(IMG / out, dpi=160)
    plt.close(fig)
    print("->", IMG / out)


def transactions(vcd):
    """Інтервали (початок, кінець) за сигналом busy."""
    up, dn = vcd.edges("busy", True), vcd.edges("busy", False)
    return list(zip(up, dn))


OWN_SDA = ["sensor.pull_sda", "slowdev.pull_sda"]
OWN_SCL = ["sensor.pull_scl", "slowdev.pull_scl"]


def main():
    v = Vcd(BUILD / "i2c_12M_100k.vcd")
    tr = transactions(v)
    pad = 6_000.0

    # 0. огляд усієї симуляції
    a, b = tr[0][0] - 20_000, tr[-1][1] + 20_000
    plot(v, a, b, [
        ("rst_n", "bit", "rst_n"), ("cmd_go", "bit", "cmd_go"), ("busy", "bit", "busy"),
        ("SCL", "line", ("scl", OWN_SCL)), ("SDA", "line", ("sda", OWN_SDA)),
        ("nack", "bit", "nack"), ("rd_valid", "bit", "rd_valid"), ("done", "bit", "done"),
    ], "Уся симуляція (12 МГц, SCL 100 кГц): 11 транзакцій", "wave_overview.png", annotate=False)

    rows_wr = [
        ("cmd_go", "bit", "cmd_go"), ("busy", "bit", "busy"), ("state", "state", "dut.u_tx.state"),
        ("SCL", "line", ("scl", OWN_SCL)), ("SDA", "line", ("sda", OWN_SDA)),
        ("wr_byte", "bus", "wr_byte"), ("wr_take", "bit", "wr_take"), ("done", "bit", "done"),
        ("nack", "bit", "nack"),
    ]
    a, b = tr[2]
    plot(v, a - pad, b + pad, rows_wr, "Запис у 0x48: покажчик 0x03, дані 0x5A 0xA5 0x3C",
         "wave_write.png")

    rows_rd = [
        ("cmd_go", "bit", "cmd_go"), ("busy", "bit", "busy"), ("state", "state", "dut.u_tx.state"),
        ("SCL", "line", ("scl", OWN_SCL)), ("SDA", "line", ("sda", OWN_SDA)),
        ("rd_byte", "bus", "rd_byte"), ("rd_valid", "bit", "rd_valid"), ("done", "bit", "done"),
    ]
    a, b = tr[4]
    plot(v, a - pad, b + pad, rows_rd, "Читання 3 байтів з 0x48 (майстер: ACK, ACK, NACK)",
         "wave_read.png")

    a, b = tr[1]
    plot(v, a - pad, b + pad, rows_wr[:5] + [("nack", "bit", "nack"), ("done", "bit", "done")],
         "Звернення до відсутньої адреси 0x11: NACK і негайний STOP", "wave_nack.png", width=10)

    # розтягування SCL: перший байт даних і ACK у записі до 0x2D
    a, b = tr[6]
    sc = [t for t in v.edges("slowdev.pull_scl", True) if a < t < b][1]
    plot(v, sc - 32_000, sc + 22_000, [
        ("state", "state", "dut.u_tx.state"), ("quarter", "bus", "dut.u_tx.quarter"),
        ("scl_low", "bit", "dut.u_tx.scl_low"), ("slave.scl", "bit", "slowdev.pull_scl"),
        ("SCL", "line", ("scl", OWN_SCL)), ("SDA", "line", ("sda", OWN_SDA)),
    ], "Clock stretching: ведений 0x2D утримує SCL у нулі 7 мкс, майстер чекає",
         "wave_stretch.png", width=11)

    # часова сітка біта на рівні тактів (12 МГц, 400 кГц)
    v4 = Vcd(BUILD / "i2c_12M_400k.vcd")
    a, b = transactions(v4)[4]                       # читання 3 байтів з 0x48
    r = [t for t in v4.edges("scl", True) if a < t < b]
    plot(v4, r[10] - 1_700, r[12] - 1_000, [
        ("clk", "bit", "clk"), ("state", "state", "dut.u_tx.state"),
        ("quarter", "bus", "dut.u_tx.quarter"), ("qcnt", "bus", "dut.u_tx.qcnt"),
        ("SCL", "line", ("scl", OWN_SCL)), ("SDA", "line", ("sda", OWN_SDA)),
        ("rx_strobe", "bit", "dut.u_tx.rx_strobe"),
    ], "Два біти читання на рівні тактів clk (12 МГц, SCL 400 кГц: QL = 9, QH = 7)",
         "wave_bit.png", annotate=False, width=13, unit="ns")


if __name__ == "__main__":
    main()
