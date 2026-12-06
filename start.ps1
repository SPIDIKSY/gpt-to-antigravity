$ErrorActionPreference = 'Stop'
$switcher = Join-Path $PSScriptRoot 'app\switcher.ps1'
Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $switcher + '"')
)
