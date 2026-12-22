---
agent: hello-pipeline
description: Перевіряє Git-репозиторій, створює або доповнює .gitignore і .gitattributes, показує стан і поточну гілку.
---

# /git-init

## Передумови
- Встановлено `git`; робочий каталог — корінь репозиторію `401CSAD20`.

## Дії
1. `git rev-parse --is-inside-work-tree`. Якщо це не репозиторій — `git init -b master`.
2. Якщо `.gitignore` немає — створи його за skill `python-layout`.
   Якщо є — **додай лише відсутні** шаблони (`.venv/`, `__pycache__/`, `.pytest_cache/`, `build/`, `dist/`, `.env`), не дублюючи наявні рядки.
3. Аналогічно для `.gitattributes` (CRLF для `*.cmd`, `*.ps1`; LF для `*.sh`).
4. Покажи `git status --short --branch` і `git branch --list`.
5. Нічого не комітить і не пушить.

## Очікуваний результат
`.gitignore` і `.gitattributes` у корені; звіт про гілку та незакомічені файли.

## Перевірка
`python tools/verify.py --static` → рядок `G1` має статус `ok` (якщо `tools/verify.py` уже існує);
інакше `git check-ignore .venv/ dist/ build/` повертає всі три шляхи.

## Повідомлення про помилку
`/git-init: git не знайдено — встановіть Git і повторіть.` або
`/git-init: .gitignore не покриває <шаблон> — додано автоматично, перевірте diff.`
