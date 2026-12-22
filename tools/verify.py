"""Реалізація команди /check: перевірка проєкту 401CSAD20 без змін у робочому каталозі.

Кожна перевірка — це функція, зареєстрована декоратором @check(група, код, опис).
Функція повертає None (успіх), рядок "SKIP: ..." (пропущено) або піднімає Fail(причина).

    python tools/verify.py            # усі перевірки, включно з pytest і складанням у тимчасовий каталог
    python tools/verify.py --static   # лише читання файлів (так робить CI перед тестами)
    python tools/verify.py --json     # машинозчитуваний звіт

Код виходу: 0 — усе гаразд, 1 — є хоча б одна невдала перевірка.
Скрипт нічого не пише в репозиторій: pytest запускається без кешу та без *.pyc,
а складання робиться в тимчасовий каталог, який видаляється після перевірки.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GH = ROOT / ".github"
AGENT = GH / "agents" / "hello-pipeline.agent.md"
SKILLS = ["python-layout", "venv-pytest-build", "ci-matrix-workflow"]
COMMANDS = ["git-init", "create-project", "create-build", "create-actions", "check"]
ORCHESTRATOR = "bootstrap"
WORKFLOW = GH / "workflows" / "ci.yml"
MUST_IGNORE = [".venv/", "__pycache__/", ".pytest_cache/", "build/", "dist/", ".env"]
SECRET_RE = re.compile(r"(ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}"
                       r"|-----BEGIN [A-Z ]*PRIVATE KEY-----)")


class Fail(Exception):
    """Перевірка не пройдена; текст винятку — коротка причина для звіту."""


REGISTRY: list[tuple[str, str, str, bool, object]] = []


def check(group: str, code: str, title: str, runtime: bool = False):
    def wrap(fn):
        REGISTRY.append((group, code, title, runtime, fn))
        return fn
    return wrap


def read(path: Path) -> str:
    if not path.is_file():
        raise Fail(f"немає файлу {path.relative_to(ROOT).as_posix()}")
    return path.read_text(encoding="utf-8")


def need_headings(path: Path, headings: list[str]) -> None:
    text = read(path)
    found = {h.strip().lower() for h in re.findall(r"^#{2,3}\s+(.+)$", text, re.M)}
    missing = [h for h in headings if not any(f.startswith(h.lower()) for f in found)]
    if missing:
        raise Fail(f"{path.relative_to(ROOT).as_posix()}: бракує розділів {missing}")


def frontmatter(path: Path) -> dict[str, str]:
    m = re.match(r"^---\r?\n(.*?)\r?\n---", read(path), re.S)
    if not m:
        raise Fail(f"{path.name}: немає YAML front matter")
    return dict(re.findall(r"^([A-Za-z_-]+):\s*(.+?)\s*$", m.group(1), re.M))


# ---------------------------------------------------------------- агент
@check("агент", "A1", "маніфест агента: роль, межі, заборони, критерії")
def _manifest():
    fm = frontmatter(AGENT)
    if "description" not in fm:
        raise Fail("у front matter маніфесту немає description")
    need_headings(AGENT, ["Роль", "Зона відповідальності", "Правила роботи з файлами",
                          "Заборонено", "Готово, коли"])


@check("агент", "A2", "skills: назва = каталог, вхід/вихід/перевірка/помилка/приклад")
def _skills():
    for name in SKILLS:
        path = GH / "skills" / name / "SKILL.md"
        if frontmatter(path).get("name") != name:
            raise Fail(f"{name}: поле name у front matter не збігається з каталогом")
        need_headings(path, ["Коли застосовувати", "Вхід", "Вихід", "Перевірка",
                             "Якщо щось пішло не так", "Приклад"])


@check("агент", "A3", "commands: 5 операцій + оркестратор, кожна прив'язана до агента")
def _commands():
    for name in COMMANDS + [ORCHESTRATOR]:
        path = GH / "prompts" / f"{name}.prompt.md"
        if frontmatter(path).get("agent") != "hello-pipeline":
            raise Fail(f"{name}.prompt.md: agent має бути hello-pipeline")
        need_headings(path, ["Передумови", "Дії", "Очікуваний результат", "Перевірка", "Повідомлення про помилку"])


@check("агент", "A4", "оркестратор викликає команди в правильному порядку і зупиняється на помилці")
def _orchestrator():
    text = read(GH / "prompts" / f"{ORCHESTRATOR}.prompt.md")
    positions = []
    for name in COMMANDS:
        m = re.search(rf"/{re.escape(name)}\b", text)
        if not m:
            raise Fail(f"оркестратор не згадує /{name}")
        positions.append(m.start())
    if positions != sorted(positions):
        raise Fail("порядок має бути: " + " -> ".join(COMMANDS))
    if "зупин" not in text.lower():
        raise Fail("не описано зупинку при помилці")


# ---------------------------------------------------------------- проєкт
@check("проєкт", "P1", "вихідні файли, тести, скрипти запуску, документація")
def _layout():
    required = ["src/hello_app/__init__.py", "src/hello_app/core.py", "src/hello_app/cli.py",
                "src/hello_app/__main__.py", "tests/test_core.py", "tests/test_cli.py",
                "pyproject.toml", "requirements-dev.txt", "run.sh", "run.cmd", "run.ps1",
                "ci/ci.sh", "ci/ci.cmd", "tools/make_dist.py", "README.md", ".gitignore",
                "docs/architecture.md", "docs/usage.md", "docs/ai-log.md"]
    missing = [f for f in required if not (ROOT / f).is_file()]
    if missing:
        raise Fail("відсутні: " + ", ".join(missing))


@check("проєкт", "P2", "pyproject.toml: pytest налаштовано на src/ і tests/")
def _pyproject():
    text = read(ROOT / "pyproject.toml")
    for needle in ("[tool.pytest.ini_options]", 'pythonpath = ["src"]', 'testpaths = ["tests"]'):
        if needle not in text:
            raise Fail(f"бракує {needle}")
    if "pytest" not in read(ROOT / "requirements-dev.txt"):
        raise Fail("pytest не вказано в requirements-dev.txt")


@check("проєкт", "P3", "тест BasicAddition присутній")
def _basic_addition_present():
    if not re.search(r"^def test_basic_addition\(", read(ROOT / "tests" / "test_core.py"), re.M):
        raise Fail("у tests/test_core.py немає test_basic_addition")


@check("проєкт", "P4", "README містить ПІБ, групу, варіант")
def _readme():
    text = read(ROOT / "README.md")
    for needle in ("Хитренко", "КІ-401", "Варіант"):
        if needle not in text:
            raise Fail(f"у README немає «{needle}»")


# ---------------------------------------------------------------- CI
@check("ci", "C1", "workflow: push/pull_request на develop і master")
def _triggers():
    text = read(WORKFLOW)
    for needle in ("push:", "pull_request:", "develop", "master"):
        if needle not in text:
            raise Fail(f"у ci.yml немає {needle}")


@check("ci", "C2", "workflow: матриця ubuntu / windows / macos")
def _matrix():
    text = read(WORKFLOW)
    missing = [os_ for os_ in ("ubuntu-latest", "windows-latest", "macos-latest") if os_ not in text]
    if missing:
        raise Fail(f"у матриці бракує {missing}")
    if "${{ matrix.os }}" not in text:
        raise Fail("runs-on не використовує matrix.os")


@check("ci", "C3", "workflow лише викликає ci/ci.sh і ci/ci.cmd та публікує dist/")
def _steps():
    text = read(WORKFLOW)
    for needle in ("ci/ci.sh", r"ci\ci.cmd", "actions/upload-artifact", "dist/"):
        if needle not in text:
            raise Fail(f"у ci.yml немає {needle}")
    # Дивимось лише на команди кроків (run:), а не на коментарі чи назви кроків.
    run_cmds = re.findall(r"^\s*run:\s*(.+)$", text, re.M)
    extra = [cmd.strip() for cmd in run_cmds if cmd.strip() not in ("bash ci/ci.sh", r"ci\ci.cmd")]
    if extra:
        raise Fail(f"логіка складання має бути в ci-скриптах, а не в ci.yml: {extra[0]!r}")


@check("ci", "C4", "workflow — коректний YAML без секретів")
def _yaml():
    text = read(WORKFLOW)
    if "secrets." in text:
        raise Fail("workflow звертається до secrets.*")
    if "\t" in text:
        raise Fail("YAML містить табуляцію")
    try:
        import yaml  # type: ignore[import-not-found]
    except ImportError:
        return "SKIP: PyYAML не встановлено — перевірено лише текстово"
    data = yaml.safe_load(text)
    if "jobs" not in data:
        raise Fail("у YAML немає ключа jobs")


# ---------------------------------------------------------------- git і секрети
@check("git", "G1", ".gitignore закриває venv, кеші, build/, dist/, .env")
def _gitignore():
    lines = {ln.strip() for ln in read(ROOT / ".gitignore").splitlines()}
    missing = [p for p in MUST_IGNORE if p not in lines]
    if missing:
        raise Fail(f"бракує шаблонів {missing}")


def _git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True)


@check("git", "G2", "під контролем Git немає venv/build/dist/кешів")
def _tracked():
    try:
        probe = _git("rev-parse", "--is-inside-work-tree")
    except FileNotFoundError:
        return "SKIP: git не встановлено"
    if probe.returncode != 0:
        return "SKIP: каталог ще не є Git-репозиторієм"
    bad = [f for f in _git("ls-files").stdout.splitlines()
           if re.search(r"(^|/)(\.venv|venv|build|dist|__pycache__|\.pytest_cache)/|\.env$", f)]
    if bad:
        raise Fail("закомічено: " + ", ".join(bad[:5]))


@check("git", "G3", "у текстових файлах немає токенів і приватних ключів")
def _secrets():
    skip_dirs = {".git", ".venv", "venv", "build", "dist", "__pycache__", ".pytest_cache"}
    for path in ROOT.rglob("*"):
        if path.is_dir() or skip_dirs & set(path.relative_to(ROOT).parts):
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if SECRET_RE.search(text):
            raise Fail(f"схоже на секрет у {path.relative_to(ROOT).as_posix()}")


# ---------------------------------------------------------------- виконання
def _python() -> str:
    for cand in (ROOT / ".venv" / "bin" / "python", ROOT / ".venv" / "Scripts" / "python.exe"):
        if cand.exists():
            return str(cand)
    return sys.executable


def _env() -> dict:
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1", PYTHONUTF8="1")
    env["PYTHONPATH"] = str(ROOT / "src")
    return env


@check("запуск", "R1", "pytest проходить, test_basic_addition PASSED", runtime=True)
def _pytest():
    cmd = [_python(), "-m", "pytest", "-v", "-p", "no:cacheprovider", str(ROOT / "tests")]
    done = subprocess.run(cmd, cwd=ROOT, env=_env(), capture_output=True, text=True, timeout=300)
    if "No module named pytest" in done.stderr:
        raise Fail("pytest не встановлено у .venv — запустіть /create-build або ci/ci.sh")
    tail = (done.stdout.strip().splitlines() or ["(порожній вивід)"])[-1]
    if done.returncode != 0:
        failed = [ln for ln in done.stdout.splitlines() if ln.startswith("FAILED")]
        raise Fail((failed[0] if failed else tail)[:110])
    if not re.search(r"test_basic_addition PASSED", done.stdout):
        raise Fail("у виводі pytest немає test_basic_addition PASSED")
    return f"OK: {tail.strip('= ')}"


@check("запуск", "R2", "складання у тимчасовий каталог і запуск hello.pyz", runtime=True)
def _build_and_run():
    with tempfile.TemporaryDirectory(prefix="verify-dist-") as tmp:
        built = subprocess.run([_python(), str(ROOT / "tools" / "make_dist.py"), "--out", tmp],
                               cwd=ROOT, env=_env(), capture_output=True, text=True, timeout=120)
        if built.returncode != 0:
            raise Fail("make_dist.py: " + (built.stderr.strip().splitlines() or ["?"])[-1])
        for name in ("hello.pyz", "hello", "hello.cmd", "SHA256SUMS"):
            if not (Path(tmp) / name).is_file():
                raise Fail(f"складання не створило {name}")
        env = _env()
        env.pop("PYTHONPATH")  # архів має працювати без src/ у шляху
        ran = subprocess.run([_python(), str(Path(tmp) / "hello.pyz")], env=env,
                             capture_output=True, text=True, timeout=60)
        if ran.stdout.strip() != "Hello, World!":
            raise Fail(f"hello.pyz вивів {ran.stdout.strip()!r}, очікувалось 'Hello, World!'")


# ---------------------------------------------------------------- звіт
def run(static: bool) -> list[dict]:
    results = []
    for group, code, title, runtime, fn in REGISTRY:
        if runtime and static:
            status, note = "skip", "режим --static"
        else:
            try:
                note = fn() or ""
                status = "skip" if note.startswith("SKIP") else "ok"
                note = note.removeprefix("SKIP: ").removeprefix("OK: ")
            except Fail as exc:
                status, note = "fail", str(exc)
            except Exception as exc:  # непередбачена помилка теж має бути видимою
                status, note = "fail", f"{type(exc).__name__}: {exc}"
        results.append({"group": group, "code": code, "title": title, "status": status, "note": note})
    return results


def render(results: list[dict]) -> str:
    marks = {"ok": " ok ", "fail": "FAIL", "skip": "skip"}
    out, group = [f"verify.py :: {ROOT.name}"], None
    for r in results:
        if r["group"] != group:
            group = r["group"]
            out.append(f"\n[{group}]")
        line = f"  {marks[r['status']]}  {r['code']}  {r['title']}"
        out.append(line + (f"\n              -> {r['note']}" if r["note"] else ""))
    count = {k: sum(r["status"] == k for r in results) for k in marks}
    verdict = "ПРОЄКТ ГОТОВИЙ" if count["fail"] == 0 else "Є ПОМИЛКИ — див. рядки FAIL"
    out.append("\n" + "-" * 64)
    out.append(f"разом: ok={count['ok']} fail={count['fail']} skip={count['skip']}  =>  {verdict}")
    return "\n".join(out)


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description="Перевірка проєкту без змін (команда /check).")
    ap.add_argument("--static", action="store_true", help="не запускати pytest і складання")
    ap.add_argument("--json", action="store_true", help="вивести результат у JSON")
    args = ap.parse_args(argv)
    results = run(args.static)
    print(json.dumps(results, ensure_ascii=False, indent=2) if args.json else render(results))
    return 1 if any(r["status"] == "fail" for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
