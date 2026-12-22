---
agent: hello-pipeline
description: Створює каркас Python-пакета hello_app, README.md з даними студента за skill python-layout.
---

# /create-project

## Передумови
- Виконано `/git-init`.

## Дії
1. Застосуй skill `python-layout` (`.github/skills/python-layout/SKILL.md`).
2. Для кожного вихідного файлу: якщо файл існує — порівняй із вимогами skill і внеси лише відсутнє.
3. Не створюй тести і скрипти складання — це зона `/create-build`.

## Очікуваний результат
`src/hello_app/{__init__,core,cli,__main__}.py`, `README.md`, `.gitignore`, `.gitattributes`.

## Перевірка
```bash
PYTHONPATH=src python3 -m hello_app    # Hello, World!
```

## Повідомлення про помилку
`/create-project: hello_app не запускається (<перший рядок traceback>) — виправляю core.py/cli.py.`
