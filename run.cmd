@echo off
rem Запуск Hello World у віртуальному середовищі .venv (Windows cmd).
rem Приклад: run.cmd --name Viktor
setlocal
set "HERE=%~dp0"
if not exist "%HERE%.venv\Scripts\python.exe" (
  echo [run] creating virtual environment .venv 1>&2
  python -m venv "%HERE%.venv" || exit /b 1
)
set "PYTHONPATH=%HERE%src;%PYTHONPATH%"
"%HERE%.venv\Scripts\python.exe" -m hello_app %*
exit /b %ERRORLEVEL%
