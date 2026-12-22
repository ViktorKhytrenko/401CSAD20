---
name: python-layout
description: Створення каркаса Python-пакета Hello World у src/, README.md з даними студента, .gitignore і .gitattributes. Використовуй, коли в репозиторії ще немає src/hello_app або його треба відновити.
---

# Skill: python-layout

## Коли застосовувати
- Репозиторій порожній або містить лише файли агента.
- Команда `/create-project`, або `/check` повідомив про відсутні файли групи «проєкт».

## Вхід
| Параметр | Значення за замовчуванням |
|---|---|
| Мова | Python ≥ 3.10 |
| Назва пакета | `hello_app` |
| Назва виконуваного файлу | `hello` |
| Автор / група / варіант | Хитренко Віктор Ярославович / КІ-401 / 2 |

## Вихід
- `src/hello_app/__init__.py` — `__version__`;
- `src/hello_app/core.py` — чисті функції `add(left, right)` і `build_greeting(target=None)`;
- `src/hello_app/cli.py` — `main(argv) -> int` з параметрами `--name`, `--about`, `--version`;
- `src/hello_app/__main__.py` — запуск через `python -m hello_app`;
- `README.md` — ПІБ, група, варіант, опис, запуск агента і застосунку;
- `.gitignore` (venv, кеші, build/, dist/, .env) і `.gitattributes` (CRLF для *.cmd/*.ps1, LF для *.sh).

Логіку тримай у `core.py` без `print`, щоб її можна було тестувати без перехоплення виводу.

## Перевірка
```bash
PYTHONPATH=src python3 -m hello_app            # -> Hello, World!
PYTHONPATH=src python3 -m hello_app --name KI  # -> Hello, KI!
python3 tools/verify.py --static               # група [проєкт]: P1, P4 = ok
```

## Якщо щось пішло не так
| Симптом | Причина | Дія |
|---|---|---|
| `ModuleNotFoundError: hello_app` | не задано `PYTHONPATH=src` | запускати через `run.sh` / `run.cmd` або задати змінну |
| `SyntaxError` біля `str \| None` | Python < 3.10 | встановити Python 3.10+ |
| Файл уже існує | повторний запуск | не перезаписувати; показати різницю |

## Приклад
Запит: «/create-project» у порожньому репозиторії.
Результат: створено 4 файли пакета, README і два файли налаштувань Git;
`PYTHONPATH=src python3 -m hello_app` друкує `Hello, World!`.
Типова помилка: агент кладе код у корінь (`hello.py`) замість `src/hello_app/` — тоді `P1` у `/check` дає `FAIL`.
