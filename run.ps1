# Запуск Hello World у віртуальному середовищі .venv (Windows PowerShell / pwsh).
# Приклад: .\run.ps1 --name Viktor
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$venvPy = Join-Path $here '.venv\Scripts\python.exe'
if (-not (Test-Path $venvPy)) {
    $venvPy = Join-Path $here '.venv/bin/python'   # pwsh на Linux/macOS
}
if (-not (Test-Path $venvPy)) {
    Write-Host '[run] creating virtual environment .venv'
    python -m venv (Join-Path $here '.venv')
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $venvPy = Join-Path $here '.venv\Scripts\python.exe'
    if (-not (Test-Path $venvPy)) { $venvPy = Join-Path $here '.venv/bin/python' }
}
$env:PYTHONPATH = (Join-Path $here 'src') + [IO.Path]::PathSeparator + $env:PYTHONPATH
& $venvPy -m hello_app @args
exit $LASTEXITCODE
