"""Спільні фікстури pytest."""

import os
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture
def src_env() -> dict:
    """Оточення для дочірнього процесу, у якому пакет hello_app видно з каталогу src."""
    env = dict(os.environ)
    env["PYTHONPATH"] = str(ROOT / "src") + os.pathsep + env.get("PYTHONPATH", "")
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


@pytest.fixture
def python_exe() -> str:
    return sys.executable
