param(
  [switch]$NoLaunch,
  [switch]$Uninstall,
  [switch]$NoAutostart,
  [switch]$NoAutoUpdate,
  [switch]$Quiet,
  [string]$AutoStart = '',
  [string]$AutoUpdate = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $root 'app\switcher-actions.ps1')

$startup = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
$launcher = Join-Path $startup 'gpt-to-antigravity.vbs'
$legacyLauncher = Join-Path $startup 'gpt-gemini-switcher.vbs'
$startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$shortcutPath = Join-Path $startMenu 'GPT to Antigravity.lnk'
$legacyShortcut = Join-Path $startMenu 'GPT Gemini Switcher.lnk'
$runtimeDir = Join-Path $root 'runtime'
$settingsFile = Join-Path $runtimeDir 'settings.json'

foreach ($old in $legacyLauncher, $legacyShortcut) {
  if (Test-Path -LiteralPath $old -PathType Leaf) { Remove-Item -LiteralPath $old -Force }
}

if ($Uninstall) {
  if (Test-Path -LiteralPath $launcher -PathType Leaf) {
    Remove-Item -LiteralPath $launcher -Force
    if (-not $Quiet) { Write-Output "Removed startup entry: $launcher" }
  }
  if (Test-Path -LiteralPath $shortcutPath -PathType Leaf) {
    Remove-Item -LiteralPath $shortcutPath -Force
    if (-not $Quiet) { Write-Output "Removed Start Menu shortcut: $shortcutPath" }
  }
  $cleared = @(Clear-GlobalAntigravityGatewayEnv)
  if ($cleared.Count -and -not $Quiet) { Write-Output "Cleared global env vars: $($cleared -join ', ')" }
  if (-not $Quiet) { Write-Output 'Existing runtime and profile data were preserved.' }
  return
}

$useAutoStart = $true
$useAutoUpdate = $true
if (Test-Path -LiteralPath $settingsFile -PathType Leaf) {
  try {
    $saved = Get-Content -LiteralPath $settingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -ne $saved.autoStart) { $useAutoStart = [bool]$saved.autoStart }
    if ($null -ne $saved.autoUpdate) { $useAutoUpdate = [bool]$saved.autoUpdate }
  } catch {
    Write-Verbose 'Ignoring invalid runtime/settings.json.'
  }
}
if ($AutoStart -ne '') { $useAutoStart = $AutoStart -match '^(true|1|yes)$' }
if ($AutoUpdate -ne '') { $useAutoUpdate = $AutoUpdate -match '^(true|1|yes)$' }
if ($NoAutostart) { $useAutoStart = $false }
if ($NoAutoUpdate) { $useAutoUpdate = $false }

$null = New-Item -ItemType Directory -Force -Path $runtimeDir
$settingsJson = @{ autoStart = $useAutoStart; autoUpdate = $useAutoUpdate } | ConvertTo-Json -Compress
[IO.File]::WriteAllText($settingsFile, $settingsJson, [Text.UTF8Encoding]::new($false))

if (-not (Get-Command node.exe,node -ErrorAction SilentlyContinue)) {
  throw 'Node.js is required. Install it first: winget install OpenJS.NodeJS.LTS'
}

$ccgpShim = Join-Path $env:APPDATA 'npm\ccgp.cmd'
if (-not (Get-Command ccgp.exe,ccgp.cmd -ErrorAction SilentlyContinue) -and -not (Test-Path -LiteralPath $ccgpShim -PathType Leaf)) {
  $npm = Get-Command npm.cmd,npm -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $npm) { throw 'npm is required to install @cc-go-proxy/ccgp.' }
  if (-not $Quiet) { Write-Output '[*] Installing @cc-go-proxy/ccgp...' }
  & $npm.Source install -g @cc-go-proxy/ccgp
  if ($LASTEXITCODE -ne 0 -or (-not (Get-Command ccgp.exe,ccgp.cmd -ErrorAction SilentlyContinue) -and -not (Test-Path -LiteralPath $ccgpShim -PathType Leaf))) {
    throw 'Failed to install @cc-go-proxy/ccgp.'
  }
}

$profilePath = Join-Path $root 'app\profiles.json'
if (-not (Test-Path -LiteralPath $profilePath -PathType Leaf)) {
  $defaultDataDir = Join-Path $env:APPDATA 'Antigravity'
  $runningDataDir = Get-RunningAntigravityDataDir $defaultDataDir
  $detectedDataDir = Resolve-AntigravityDataDir -ConfiguredDataDir $defaultDataDir -DefaultDataDir $defaultDataDir -RunningDataDir $runningDataDir
  $template = Get-Content -LiteralPath (Join-Path $root 'profiles.example.json') -Raw -Encoding UTF8
  $template = $template.Replace('%APPDATA%\\Antigravity', $detectedDataDir.Replace('\','\\')).Replace('%APPDATA%', $env:APPDATA.Replace('\','\\')).Replace('%LOCALAPPDATA%', $env:LOCALAPPDATA.Replace('\','\\')).Replace('%ROOT%', $root.Replace('\','\\'))
  [IO.File]::WriteAllText($profilePath, $template, [Text.UTF8Encoding]::new($false))
}

& (Join-Path $root 'app\install-webview.ps1')

$cleared = @(Clear-GlobalAntigravityGatewayEnv)
if ($cleared.Count -and -not $Quiet) { Write-Output "[+] Cleared global env vars: $($cleared -join ', ')" }

$startPath = Join-Path $root 'start.ps1'
if ($useAutoStart) {
  $null = New-Item -ItemType Directory -Force -Path $startup
  $vbs = 'Set shell = CreateObject("WScript.Shell")' + "`r`n" + 'shell.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""' + $startPath + '""", 0, False' + "`r`n"
  [System.IO.File]::WriteAllText($launcher, $vbs, [System.Text.Encoding]::Unicode)
  if (-not $Quiet) { Write-Output "[+] Installed startup entry: $launcher" }
} elseif (Test-Path -LiteralPath $launcher -PathType Leaf) {
  Remove-Item -LiteralPath $launcher -Force
  if (-not $Quiet) { Write-Output "[*] Autostart disabled; removed: $launcher" }
}

$null = New-Item -ItemType Directory -Force -Path $startMenu
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
$shortcut.Arguments = '"' + (Join-Path $root 'Start.vbs') + '"'
$shortcut.WorkingDirectory = $root
$shortcut.IconLocation = Join-Path $root 'app\switcher.ico'
$shortcut.Description = 'GPT to Antigravity'
$shortcut.Save()

if (-not $Quiet) {
  Write-Output "[+] Installed Start Menu shortcut: $shortcutPath"
  Write-Output "[*] Settings: autoStart=$useAutoStart, autoUpdate=$useAutoUpdate"
  Write-Output '[*] Existing runtime and profile data were not overwritten.'
}

if (-not $NoLaunch) {
  $null = Stop-SwitcherProcess $root
  & $startPath
}
