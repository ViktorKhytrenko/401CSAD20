---
agent: hello-pipeline
description: Створює .github/workflows/ci.yml з матрицею Windows/Linux/macOS за skill ci-matrix-workflow.
---

# /create-actions

## Передумови
- `ci/ci.sh` локально завершується рядком `CI OK` (`/create-build`).

## Дії
1. Застосуй skill `ci-matrix-workflow`.
2. Якщо `ci.yml` існує — не створюй другий workflow; онови наявний, зберігши назву `ci`.
3. Не додавай у workflow секрети, токени чи кроки деплою.

## Очікуваний результат
`.github/workflows/ci.yml` з однією job `pipeline` і матрицею `ubuntu-latest`, `windows-latest`, `macos-latest`.

## Перевірка
`python tools/verify.py --static` → `C1`–`C4` мають статус `ok`.

## Повідомлення про помилку
`/create-actions: C<n> FAIL — <причина з verify.py>; виправлено/потрібне рішення користувача.`
