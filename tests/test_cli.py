"""Тести інтерфейсу командного рядка: виклик main() та запуск окремого процесу."""

import subprocess

from hello_app import __version__
from hello_app.cli import main


def test_main_prints_hello_world(capsys):
    assert main([]) == 0
    assert capsys.readouterr().out == "Hello, World!\n"


def test_main_with_name(capsys):
    main(["--name", "KI-401"])
    assert capsys.readouterr().out.splitlines()[0] == "Hello, KI-401!"


def test_about_line_mentions_version(capsys):
    main(["--about"])
    lines = capsys.readouterr().out.splitlines()
    assert len(lines) == 2 and lines[1].startswith(f"hello {__version__} |")


def test_module_runs_as_process(python_exe, src_env):
    done = subprocess.run(
        [python_exe, "-m", "hello_app"], env=src_env, capture_output=True, text=True, timeout=60
    )
    assert done.returncode == 0, done.stderr
    assert done.stdout.strip() == "Hello, World!"
