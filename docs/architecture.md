# Архітектура агента hello-pipeline

## Яку проблему вирішує агент
Без агента студент щоразу вручну створює однакові речі: структуру пакета, venv, тести,
скрипти для трьох ОС, workflow. Помилки в цих кроках типові (не той рядок у `.gitignore`,
LF у `.cmd`, логіка складання в YAML замість скриптів). Агент перетворює вимоги методички
на відтворюваний сценарій: ті самі команди дають той самий результат, а `/check`
не дозволяє оголосити роботу завершеною, поки є помилки.

## Компоненти і відповідність файлів
Copilot у VS Code використовує власні каталоги; відповідність рекомендованій структурі:

| Роль за методичкою | Файл у репозиторії | Примітка |
|---|---|---|
| agent manifest | `.github/agents/hello-pipeline.agent.md` | custom agent Copilot |
| skill «project-scaffold» | `.github/skills/python-layout/SKILL.md` | інша назва, та сама функція |
| skill «build-and-test» | `.github/skills/venv-pytest-build/SKILL.md` | |
| skill «github-actions» | `.github/skills/ci-matrix-workflow/SKILL.md` | |
| command git-init … check | `.github/prompts/<назва>.prompt.md` | prompt files Copilot, виклик `/<назва>` |
| orchestrator init | `.github/prompts/bootstrap.prompt.md` | `/init` у Copilot зайнятий вбудованою командою |
| система складання | `pyproject.toml`, `run.*`, `ci/ci.*`, `tools/make_dist.py` | замість CMakeLists.txt |
| реалізація check | `tools/verify.py` | Python, без сторонніх залежностей |

## Потік даних між етапами
```
/git-init ──► .gitignore, .gitattributes
     │
/create-project ──► src/hello_app/*, README.md          (skill python-layout)
     │
/create-build ──► pyproject.toml, tests/, run.*, ci/*, tools/make_dist.py   (skill venv-pytest-build)
     │                └─► .venv/, build/reports/junit.xml, dist/  (ігноруються Git)
/create-actions ──► .github/workflows/ci.yml            (skill ci-matrix-workflow)
     │
/check ──► tools/verify.py ──► звіт ok/FAIL/skip + код виходу
```
Кожен наступний крок використовує файли попереднього як вхід (див. таблицю в `bootstrap.prompt.md`).

## Обробка помилок оркестратором
- Після кожного кроку перевіряється умова переходу. Якщо вона не виконана — `/bootstrap`
  зупиняється з повідомленням `зупинено на кроці <n>` і не виконує решту.
- Успіх оголошується лише за кодом виходу 0 у `tools/verify.py`.
- Команди ідемпотентні: існуючі файли не перезаписуються, лише доповнюються відсутнім,
  тому повторний запуск не руйнує проєкт.

## Як влаштована перевірка
`tools/verify.py` — реєстр функцій-перевірок (декоратор `@check`), згрупованих у
`[агент]`, `[проєкт]`, `[ci]`, `[git]`, `[запуск]`. Перевірки групи `[запуск]` пропускаються
з `--static`; так їх викликає CI перед тестами. Скрипт не змінює робочий каталог: pytest
запускається з `-p no:cacheprovider` і `PYTHONDONTWRITEBYTECODE=1`, складання — у тимчасовий каталог.
