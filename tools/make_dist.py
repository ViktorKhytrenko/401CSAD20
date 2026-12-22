"""Складання виконуваних файлів hello у каталог dist/ (лише стандартна бібліотека).

Результат:
    dist/hello.pyz   — zipapp з пакетом hello_app (запуск: python dist/hello.pyz)
    dist/hello       — той самий архів із shebang і правом виконання (Linux/macOS: ./dist/hello)
    dist/hello.cmd   — обгортка для Windows (dist\\hello.cmd)
    dist/SHA256SUMS  — контрольні суми файлів

Скрипт ідемпотентний: щоразу перезаписує лише вміст каталогу виводу.
Параметр --out дозволяє зібрати в інший каталог (так робить tools/verify.py, щоб не чіпати dist/).
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import stat
import sys
import tempfile
import zipapp
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "src" / "hello_app"
CMD_WRAPPER = '@echo off\r\npython "%~dp0hello.pyz" %*\r\n'


def build(out_dir: Path) -> list[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="hello-stage-") as stage:
        # Копіюємо пакет без кешів, щоб у архів не потрапили *.pyc.
        shutil.copytree(PACKAGE, Path(stage) / "hello_app",
                        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        pyz = out_dir / "hello.pyz"
        zipapp.create_archive(stage, target=pyz, interpreter="/usr/bin/env python3",
                              main="hello_app.cli:main", compressed=True)
    unix = out_dir / "hello"
    shutil.copyfile(pyz, unix)
    unix.chmod(unix.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    (out_dir / "hello.cmd").write_bytes(CMD_WRAPPER.encode("ascii"))
    made = [pyz, unix, out_dir / "hello.cmd"]
    sums = "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in made)
    (out_dir / "SHA256SUMS").write_text(sums, encoding="ascii")
    return made + [out_dir / "SHA256SUMS"]


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=ROOT / "dist", help="каталог результату (типово dist/)")
    args = ap.parse_args(argv)
    for path in build(args.out.resolve()):
        print(f"built {path.name:<11} {path.stat().st_size:>6} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
