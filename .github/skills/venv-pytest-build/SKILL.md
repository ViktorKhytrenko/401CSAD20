---
name: venv-pytest-build
description: Налаштування віртуального середовища, скриптів запуску, pytest-тестів і складання виконуваного hello (zipapp) для Linux, macOS і Windows. Використовуй після python-layout.
---

# Skill: venv-pytest-build

## Коли застосовувати
- Пакет `src/hello_app` уже існує, але немає тестів, скриптів запуску або складання.
- Команда `/create-build`.

## Вхід
- Пакет `src/hello_app` з функціями `add` і `build_greeting`;
- версія тестового фреймворку: `pytest>=8,<9`;
- назва каталогу середовища: `.venv` (в корені, ігнорується Git).

## Вихід
| Файл | Призначення |
|---|---|
| `pyproject.toml` | метадані, `[project.scripts] hello`, налаштування pytest (`pythonpath = ["src"]`) |
| `requirements-dev.txt` | `pytest` |
| `tests/test_core.py` | `test_basic_addition` + граничні випадки, привітання |
| `tests/test_cli.py` | `main()` через `capsys`, запуск `python -m hello_app` окремим процесом |
| `run.sh`, `run.cmd`, `run.ps1` | створюють `.venv` за потреби і запускають застосунок |
| `tools/make_dist.py` | збирає `dist/hello.pyz`, `dist/hello`, `dist/hello.cmd`, `dist/SHA256SUMS` |
| `ci/ci.sh`, `ci/ci.cmd` | 6 етапів: venv → залежності → `verify --static` → pytest → складання → димовий запуск |

## Перевірка
```bash
./ci/ci.sh                          # останній рядок: CI OK
./dist/hello                        # Hello, World!
.venv/bin/python -m pytest -q       # усі тести passed
git status --short                  # немає .venv/, build/, dist/
```
Windows: `ci\ci.cmd`, `dist\hello.cmd`, `.venv\Scripts\python -m pytest -q`.

## Якщо щось пішло не так
| Симптом | Дія |
|---|---|
| `No module named pytest` | `.venv/bin/python -m pip install -r requirements-dev.txt` |
| `Permission denied: ./ci/ci.sh` | `git update-index --chmod=+x ci/ci.sh run.sh` |
| `ci.cmd` падає на `goto` або мітках | файл збережено з LF — перевірити `.gitattributes`, перезберегти з CRLF |
| `UnicodeEncodeError` у консолі Windows | у скриптах задано `PYTHONUTF8=1`; не прибирати |
| тест падає | виправити код, а не тест; записати випадок у `docs/ai-log.md` |

## Приклад
Запит: «/create-build».
Результат: `ci/ci.sh` друкує шість заголовків `=== n/6 ... ===`, pytest — `14 passed`,
`dist/hello` друкує `Hello, World!`.
Типова помилка: zipapp зібрано разом із `__pycache__` — `make_dist.py` копіює пакет з `ignore_patterns("__pycache__", "*.pyc")`.
