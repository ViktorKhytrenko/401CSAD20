# Використання: агент, застосунок, перевірка

## 1. Що потрібно встановити
- Python 3.10+ (`python3 --version`, на Windows `python --version`);
- Git;
- VS Code з розширеннями **GitHub Copilot** і **GitHub Copilot Chat** (вхід під власним акаунтом з Copilot Student).

## 2. Запуск агента в VS Code
1. `File → Open Folder…` → корінь репозиторію.
2. Відкрити Copilot Chat (`Ctrl+Alt+I` / `⌃⌘I`), у списку режимів вибрати **Agent**,
   у списку агентів — **hello-pipeline** (файл `.github/agents/hello-pipeline.agent.md`).
3. Повний сценарій:
   ```
   /bootstrap
   ```
4. Окремі операції:

| Команда | Що робить |
|---|---|
| `/git-init` | перевіряє Git, доповнює `.gitignore` і `.gitattributes`, показує стан |
| `/create-project` | каркас `src/hello_app`, README |
| `/create-build` | venv-скрипти, pytest, складання `dist/`, запускає `ci/ci.sh` |
| `/create-actions` | `.github/workflows/ci.yml` |
| `/check` | `tools/verify.py` — лише перевірка |

Copilot перед виконанням терміналу просить підтвердження — перегляньте команду, перш ніж натиснути **Continue**.

## 3. Запуск без агента (ті самі кроки вручну)

### Linux / macOS
```bash
./run.sh                    # Hello, World!   (перший запуск створює .venv)
./run.sh --name KI-401      # Hello, KI-401!
./ci/ci.sh                  # 6 етапів, наприкінці "CI OK"
./dist/hello                # зібраний виконуваний файл
python3 tools/verify.py     # /check
```

### Windows (cmd)
```bat
run.cmd
ci\ci.cmd
dist\hello.cmd
.venv\Scripts\python tools\verify.py
```

### Windows (PowerShell)
```powershell
.\run.ps1 --about
ci\ci.cmd
```
Якщо PowerShell забороняє скрипти: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

## 4. Демонстрація реакції на зламану перевірку
1. У `src/hello_app/core.py` замінити `return left + right` на `return left - right`.
2. `python3 tools/verify.py` → рядок `FAIL  R1 ... FAILED tests/test_core.py::test_basic_addition`, код виходу 1.
3. `./ci/ci.sh` зупиняється на етапі `4/6 тести`; у GitHub Actions job стає червоною.
4. Повернути `+`, повторити `verify.py` → `ПРОЄКТ ГОТОВИЙ`.

## 5. Що не потрапляє в Git
`.venv/`, `build/` (звіт JUnit), `dist/` (виконувані файли), `__pycache__/`, `.pytest_cache/`, `.env` —
див. `.gitignore`. Готові виконувані файли публікуються як артефакти GitHub Actions `hello-Linux`, `hello-Windows`, `hello-macOS`.
