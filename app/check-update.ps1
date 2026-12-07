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
$versionFile = Join-Path $runtimeDir 'installed-version.txt'
$commitFile = Join-Path $runtimeDir 'installed-commit.txt'
$settingsFile = Join-Path $runtimeDir 'settings.json'
$pkgFile = Join-Path $root 'package.json'

$autoUpdateEnabled = $true
if (Test-Path -LiteralPath $settingsFile -PathType Leaf) {
  try {
    $savedSettings = Get-Content -LiteralPath $settingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -ne $savedSettings.autoUpdate) { $autoUpdateEnabled = [bool]$savedSettings.autoUpdate }
  } catch {
    Write-Verbose 'Ignoring invalid runtime/settings.json.'
  }
}

if (-not $autoUpdateEnabled -and -not $Force -and -not $CheckOnly) { return }

if (-not $Force -and -not $CheckOnly -and (Test-Path -LiteralPath $lastCheckFile -PathType Leaf)) {
  try {
    $lastCheck = [DateTimeOffset]::Parse((Get-Content -LiteralPath $lastCheckFile -Raw).Trim()).UtcDateTime
    if (([DateTime]::UtcNow - $lastCheck).TotalHours -lt [double]$cfg.checkIntervalHours) { return }
  } catch {
    Write-Verbose 'Ignoring invalid last-update-check timestamp.'
  }
}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$mode = ''
$remote = ''

if ($cfg.updateChannel -eq 'release') {
  try {
    $release = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$($cfg.repo)/releases/latest" `
      -Headers @{ 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8
    if ($release.tag_name -and $release.tag_name -match '\A[A-Za-z0-9._-]+\z') {
      $mode = 'release'
      $remote = [string]$release.tag_name
    }
  } catch {
    Write-Verbose 'Release lookup failed; falling back to branch check.'
  }
}

if (-not $remote) {
  $sha = (Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$($cfg.repo)/commits/$($cfg.branch)" `
    -Headers @{ Accept = 'application/vnd.github.sha'; 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8).Trim()
  if ($sha -notmatch '\A[0-9a-f]{40}\z') {
    throw 'Unexpected commit SHA from GitHub.'
  }
  $mode = 'branch'
  $remote = $sha
}

function Test-RemoteVersionNewer([string]$LocalVersion, [string]$RemoteVersion) {
  if (-not $RemoteVersion) { return $false }
  if (-not $LocalVersion) { return $true }
  $localMatch = [regex]::Match($LocalVersion, '\Av?(\d+\.\d+\.\d+)\z')
  $remoteMatch = [regex]::Match($RemoteVersion, '\Av?(\d+\.\d+\.\d+)\z')
  if ($localMatch.Success -and $remoteMatch.Success) {
    return ([Version]$remoteMatch.Groups[1].Value -gt [Version]$localMatch.Groups[1].Value)
  }
  return ($LocalVersion -ne $RemoteVersion)
}

$isGit = Test-Path -LiteralPath (Join-Path $root '.git')
$local = if (Test-Path -LiteralPath $versionFile -PathType Leaf) {
  (Get-Content -LiteralPath $versionFile -Raw -Encoding UTF8).Trim()
} elseif (Test-Path -LiteralPath $commitFile -PathType Leaf) {
  (Get-Content -LiteralPath $commitFile -Raw -Encoding UTF8).Trim()
} elseif ($mode -eq 'release' -and (Test-Path -LiteralPath $pkgFile -PathType Leaf)) {
  'v' + (Get-Content -LiteralPath $pkgFile -Raw -Encoding UTF8 | ConvertFrom-Json).version
} else { '' }
$updateAvailable = Test-RemoteVersionNewer $local $remote

if ($CheckOnly) {
  @{ channel = $mode; local = $local; remote = $remote; updateAvailable = $updateAvailable; autoUpdate = $autoUpdateEnabled; isGit = $isGit } | ConvertTo-Json -Compress
  return
}

$null = New-Item -ItemType Directory -Force -Path $logDir
if (-not $updateAvailable) {
  [IO.File]::WriteAllText($lastCheckFile, [DateTime]::UtcNow.ToString('o'), [Text.UTF8Encoding]::new($false))
  return
}

$logLine = "$([DateTime]::UtcNow.ToString('o')) Updating ($mode) $local -> $remote`r`n"
[IO.File]::AppendAllText((Join-Path $logDir 'updater.log'), $logLine, [Text.UTF8Encoding]::new($false))

$boot = Join-Path $root 'bootstrap.ps1'
if ($mode -eq 'release') {
  & $boot -Install -Repo $cfg.repo -Tag $remote -InstallDir $root -NoLaunch
} else {
  & $boot -Install -Repo $cfg.repo -Branch $cfg.branch -InstallDir $root -CommitSha $remote -NoLaunch
}
[IO.File]::WriteAllText($lastCheckFile, [DateTime]::UtcNow.ToString('o'), [Text.UTF8Encoding]::new($false))

. (Join-Path $PSScriptRoot 'switcher-actions.ps1')
$null = Stop-SwitcherProcess $root
& (Join-Path $root 'start.ps1')
