# 401CSAD20 — AI-агент для Python Hello World з CI/CD

Лабораторна робота № 1 з дисципліни «Автоматизація проєктування комп'ютерних систем».

| | |
|---|---|
| Студент | Хитренко Віктор Ярославович |
| Група | КІ-401 (№ 20 у списку) |
| Варіант | 2 — Python, venv + скрипт запуску, pytest |
| AI-інструмент | GitHub Copilot (VS Code, режим агента) |

## Що тут є
Репозиторій містить AI-агента `hello-pipeline` для GitHub Copilot і результат його роботи —
мінімальний кросплатформний застосунок `hello`, що друкує `Hello, World!`,
з юніт-тестами pytest і CI у GitHub Actions на Windows, Linux та macOS.

```
.github/agents/hello-pipeline.agent.md   маніфест агента
.github/skills/<назва>/SKILL.md          3 skills: python-layout, venv-pytest-build, ci-matrix-workflow
.github/prompts/*.prompt.md              5 команд + оркестратор /bootstrap
.github/workflows/ci.yml                 CI-матриця ubuntu / windows / macos
src/hello_app/                           код застосунку
tests/                                   pytest
run.sh, run.cmd, run.ps1                 запуск через .venv
ci/ci.sh, ci/ci.cmd                      конвеєр: venv -> pytest -> dist/ -> димовий запуск
tools/make_dist.py                       складання dist/hello(.pyz, .cmd)
tools/verify.py                          реалізація /check
docs/                                    архітектура, інструкція, журнал AI
```

## Запуск агента
1. Відкрити каталог репозиторію у VS Code, увійти в GitHub Copilot.
2. У Copilot Chat вибрати режим **Agent** і агента **hello-pipeline**.
3. Ввести `/bootstrap` — агент виконає `/git-init`, `/create-project`, `/create-build`, `/create-actions`, `/check`.
   Кожну команду можна запустити й окремо.

Детально — у [docs/usage.md](docs/usage.md), устрій агента — у [docs/architecture.md](docs/architecture.md).

## Запуск застосунку
Потрібен Python 3.10 або новіший.

| ОС | Запуск | Повний конвеєр (тести + складання) |
|---|---|---|
| Linux / macOS | `./run.sh --name Viktor` | `./ci/ci.sh` |
| Windows (cmd) | `run.cmd --name Viktor` | `ci\ci.cmd` |
| Windows (PowerShell) | `.\run.ps1 --name Viktor` | `ci\ci.cmd` |

Після конвеєра готові файли лежать у `dist/`: `hello` (Linux/macOS), `hello.cmd` (Windows), `hello.pyz` (будь-яка ОС: `python dist/hello.pyz`).

## Перевірка
```bash
python3 tools/verify.py          # усі перевірки
python3 tools/verify.py --static # без запуску тестів
```

## Журнал роботи з AI
[docs/ai-log.md](docs/ai-log.md)
