---
agent: hello-pipeline
description: Створює venv-скрипти запуску, pyproject.toml, pytest-тести та складання dist/ за skill venv-pytest-build і запускає їх.
---

# /create-build

## Передумови
- Є `src/hello_app/` (результат `/create-project`); встановлено Python 3.10+.

## Дії
1. Застосуй skill `venv-pytest-build`.
2. Створи відсутні файли зі списку «Вихід» skill; наявні не перезаписуй.
3. Запусти `./ci/ci.sh` (Windows: `ci\ci.cmd`) — він сам створить `.venv`, якщо його немає.
4. Переконайся, що `.venv/`, `build/`, `dist/` не з'являються в `git status`.

## Очікуваний результат
Тести проходять, `dist/hello` (`dist\hello.cmd`) друкує `Hello, World!`.

## Перевірка
Останній рядок виводу `ci/ci.sh` — `CI OK`; у виводі pytest є `test_basic_addition PASSED`.

## Повідомлення про помилку
`/create-build: етап <n/6> завершився з кодом <код>: <останній рядок>` — далі таблиця
«Якщо щось пішло не так» зі skill.
