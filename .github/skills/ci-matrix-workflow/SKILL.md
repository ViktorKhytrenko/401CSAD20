---
name: ci-matrix-workflow
description: Створення .github/workflows/ci.yml з однією job і матрицею ubuntu-latest, windows-latest, macos-latest, що викликає ci/ci.sh або ci/ci.cmd та публікує dist/ як артефакт.
---

# Skill: ci-matrix-workflow

## Коли застосовувати
- Скрипти `ci/ci.sh` і `ci/ci.cmd` уже працюють локально.
- Команда `/create-actions` або `/check` дав `FAIL` у групі `[ci]`.

## Вхід
- Скрипти конвеєра: `ci/ci.sh` (bash), `ci/ci.cmd` (cmd);
- версія Python у CI: `3.12`;
- гілки: `master`, `develop`, `feature/**`.

## Вихід
`.github/workflows/ci.yml`:
- тригери `push` (master, develop, feature/**), `pull_request` (master, develop), `workflow_dispatch`;
- `permissions: contents: read`, `concurrency` для скасування застарілих запусків;
- одна job `pipeline` з `strategy.matrix.os` = три ОС і `fail-fast: false`;
- кроки: checkout → setup-python → `bash ci/ci.sh` або `ci\ci.cmd` → upload-artifact `hello-<OS>` (dist/) і `junit-<OS>`.

У workflow не повинно бути команд pytest чи складання — лише виклик скриптів.

## Перевірка
```bash
python3 tools/verify.py --static     # група [ci]: C1..C4 = ok
```
Після push: вкладка **Actions** → запуск `ci` → три зелені job `hello / <os>` і артефакти `hello-Linux`, `hello-Windows`, `hello-macOS`.

## Якщо щось пішло не так
| Симптом | Дія |
|---|---|
| `C3 FAIL: логіка складання має бути в ci-скриптах` | прибрати pytest/make_dist із ci.yml, перенести в `ci/` |
| Linux job: `Permission denied` | біт виконання для `ci/ci.sh` (див. skill venv-pytest-build) |
| Windows job: `'ci' is not recognized` | крок має `shell: cmd` і шлях `ci\ci.cmd` |
| `No files were found with the provided path: dist/` | складання не пройшло — дивитись лог етапу `5/6` |

## Приклад
Запит: «/create-actions».
Результат: створено `ci.yml` на ~60 рядків; `/check` → `C1..C4 ok`; у GitHub — три зелені job.
Типова помилка: використано `runs-on: ubuntu-latest` без матриці — `C2` дає `FAIL`.
