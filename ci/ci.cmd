@echo off
rem CI-конвеєр для Windows. Етапи ті самі, що в ci/ci.sh.
setlocal EnableExtensions
cd /d "%~dp0.."
set PYTHONDONTWRITEBYTECODE=1
set PYTHONUTF8=1

echo === 1/6 venv ===
if not exist ".venv\Scripts\python.exe" python -m venv .venv || goto :fail
set "VPY=.venv\Scripts\python.exe"
"%VPY%" --version || goto :fail

echo === 2/6 dependencies ===
"%VPY%" -m pip install --disable-pip-version-check -q -r requirements-dev.txt || goto :fail
"%VPY%" -m pytest --version || goto :fail

echo === 3/6 static verify ===
"%VPY%" tools\verify.py --static || goto :fail

echo === 4/6 tests ===
if not exist build\reports mkdir build\reports
"%VPY%" -m pytest -v -p no:cacheprovider --junitxml=build\reports\junit.xml || goto :fail

echo === 5/6 build ===
"%VPY%" tools\make_dist.py || goto :fail

echo === 6/6 smoke run dist\hello.cmd ===
set "OUT="
for /f "delims=" %%L in ('call dist\hello.cmd') do set "OUT=%%L"
echo %OUT%
if not "%OUT%"=="Hello, World!" (
  echo ERROR: expected "Hello, World!" 1>&2
  goto :fail
)
echo CI OK
exit /b 0

:fail
echo CI FAILED 1>&2
exit /b 1
