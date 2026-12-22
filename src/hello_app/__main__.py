"""Дозволяє запуск `python -m hello_app` і запуск зібраного архіву hello.pyz."""

import sys

from hello_app.cli import main

sys.exit(main())
