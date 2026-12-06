param([switch]$Force, [switch]$CheckOnly)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$repoFile = Join-Path $PSScriptRoot 'repo.json'
if (-not (Test-Path -LiteralPath $repoFile -PathType Leaf)) { return }
$cfg = Get-Content -LiteralPath $repoFile -Raw -Encoding UTF8 | ConvertFrom-Json

if ((Test-Path -LiteralPath (Join-Path $root '.git')) -and -not $CheckOnly) {
  Write-Output 'Git repository detected; use git pull to update.'
  return
}

$runtimeDir = Join-Path $root 'runtime'
$logDir = Join-Path $runtimeDir 'logs'
$lastCheckFile = Join-Path $runtimeDir 'last-update-check.txt'
$commitFile = Join-Path $runtimeDir 'installed-commit.txt'

if (-not $Force -and -not $CheckOnly -and (Test-Path -LiteralPath $lastCheckFile -PathType Leaf)) {
  try {
    $lastCheck = [DateTimeOffset]::Parse((Get-Content -LiteralPath $lastCheckFile -Raw).Trim()).UtcDateTime
    if (([DateTime]::UtcNow - $lastCheck).TotalHours -lt [double]$cfg.checkIntervalHours) { return }
  } catch {
    Write-Verbose 'Ignoring invalid last-update-check timestamp.'
  }
}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$remoteSha = (Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$($cfg.repo)/commits/$($cfg.branch)" `
  -Headers @{ Accept = 'application/vnd.github.sha'; 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8).Trim()
if ($remoteSha -notmatch '\A[0-9a-f]{40}\z') {
  throw 'Unexpected commit SHA from GitHub.'
}

$null = New-Item -ItemType Directory -Force -Path $logDir
[IO.File]::WriteAllText($lastCheckFile, [DateTime]::UtcNow.ToString('o'), [Text.UTF8Encoding]::new($false))

$localSha = if (Test-Path -LiteralPath $commitFile -PathType Leaf) {
  (Get-Content -LiteralPath $commitFile -Raw -Encoding UTF8).Trim()
} else { '' }

if ($CheckOnly) {
  @{ local = $localSha; remote = $remoteSha; updateAvailable = ($localSha -ne $remoteSha) } | ConvertTo-Json -Compress
  return
}

if ($localSha -eq $remoteSha) { return }

$logLine = "$([DateTime]::UtcNow.ToString('o')) Updating $localSha -> $remoteSha`r`n"
[IO.File]::AppendAllText((Join-Path $logDir 'updater.log'), $logLine, [Text.UTF8Encoding]::new($false))

& (Join-Path $root 'bootstrap.ps1') -Repo $cfg.repo -Branch $cfg.branch -InstallDir $root -CommitSha $remoteSha -NoLaunch

$switcherPattern = [regex]::Escape((Join-Path $root 'app\switcher.ps1'))
$running = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object {
  $_.CommandLine -match $switcherPattern
}
foreach ($proc in $running) {
  Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Milliseconds 500
& (Join-Path $root 'start.ps1')
