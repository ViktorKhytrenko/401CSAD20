"""Точка входу командного рядка: розбирає аргументи й друкує привітання."""

from __future__ import annotations

import argparse
import platform
import sys
from typing import Sequence

from hello_app import __version__
from hello_app.core import build_greeting


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="hello", description="Друкує привітання Hello World.")
    parser.add_argument("--name", default=None, help="кого привітати (типово: World)")
    parser.add_argument("--about", action="store_true", help="показати версію застосунку та платформу")
    parser.add_argument("--version", action="version", version=f"hello {__version__}")
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    print(build_greeting(args.name))
    if args.about:
        print(f"hello {__version__} | Python {platform.python_version()} | {platform.system()}")
    return 0


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
