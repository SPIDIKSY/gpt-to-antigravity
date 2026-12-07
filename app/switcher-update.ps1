$script:UpdateQuery = $null
$script:UpdateState = @{ state = 'idle'; current = ''; latest = ''; isGit = $false; message = '' }
$script:AppVersion = 'v0.0.0'

function Get-SwitcherVersion([string]$RootDir) {
    if ($RootDir) {
        $pkgFile = [IO.Path]::Combine($RootDir, 'package.json')
        if (Test-Path -LiteralPath $pkgFile -PathType Leaf) {
            try {
                $pkg = Get-Content -LiteralPath $pkgFile -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($pkg -and $pkg.version) {
                    $ver = ([string]$pkg.version).Trim().TrimStart('v')
                    if ($ver) { return ('v' + $ver) }
                }
            } catch {
                Write-Verbose 'Ignoring invalid package.json while reading version.'
            }
        }
        $verFile = [IO.Path]::Combine($RootDir, 'runtime', 'installed-version.txt')
        if (Test-Path -LiteralPath $verFile -PathType Leaf) {
            $verText = (Get-Content -LiteralPath $verFile -Raw -Encoding UTF8).Trim()
            if ($verText) { return $verText }
        }
    }
    return 'v0.0.0'
}

function Test-SwitcherRemoteNewer([string]$LocalVersion, [string]$RemoteVersion) {
    if (-not $RemoteVersion) { return $false }
    if (-not $LocalVersion) { return $true }
    $localMatch = [regex]::Match($LocalVersion, '\Av?(\d+\.\d+\.\d+)\z')
    $remoteMatch = [regex]::Match($RemoteVersion, '\Av?(\d+\.\d+\.\d+)\z')
    if ($localMatch.Success -and $remoteMatch.Success) {
        return ([Version]$remoteMatch.Groups[1].Value -gt [Version]$localMatch.Groups[1].Value)
    }
    return ($LocalVersion -ne $RemoteVersion)
}

function Initialize-UpdateState([string]$RootDir) {
    $script:AppVersion = Get-SwitcherVersion $RootDir
    $isGit = $false
    if ($RootDir) {
        $isGit = Test-Path -LiteralPath ([IO.Path]::Combine($RootDir, '.git'))
    }
    $script:UpdateState = @{ state = 'idle'; current = $script:AppVersion; latest = ''; isGit = $isGit; message = '' }
}

function Set-TrayUpdateIndicator([string]$Tooltip, [string]$MenuText) {
    if ($script:TrayIconRef -and $Tooltip) {
        $limit = [Math]::Min(63, $Tooltip.Length)
        $script:TrayIconRef.Text = $Tooltip.Substring(0, $limit)
    }
    if ($script:TrayUpdateItem -and $MenuText) {
        $script:TrayUpdateItem.Text = $MenuText
    }
}

function Start-UpdateLookup([switch]$Interactive, [switch]$FromTray) {
    if ($script:UpdateQuery -and -not $script:UpdateQuery.Process.HasExited) { return }
    $checker = Join-Path $PSScriptRoot 'check-update.ps1'
    if (-not (Test-Path -LiteralPath $checker -PathType Leaf)) {
        $script:UpdateState = @{ state = 'error'; current = $script:AppVersion; latest = ''; isGit = $script:UpdateState.isGit; message = 'Скрипт проверки не найден.' }
        if ($Interactive -and $ui -and $ui.Result) { $ui.Result.Text = 'Скрипт проверки обновлений не найден.' }
        if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }
        return
    }

    $script:UpdateState = @{
        state = 'checking'
        current = $script:AppVersion
        latest = $script:UpdateState.latest
        isGit = $script:UpdateState.isGit
        message = ''
    }
    if ($Interactive -and $ui -and $ui.Result) { $ui.Result.Text = 'Проверяю обновления…' }
    if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }

    $start = [Diagnostics.ProcessStartInfo]::new('powershell.exe', ('-NoProfile -ExecutionPolicy Bypass -File "' + $checker + '" -CheckOnly'))
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $proc = [Diagnostics.Process]::Start($start)
    $script:UpdateQuery = @{
        Process = $proc
        Output = $proc.StandardOutput.ReadToEndAsync()
        Errors = $proc.StandardError.ReadToEndAsync()
        Interactive = [bool]$Interactive
        FromTray = [bool]$FromTray
    }
}

function Start-UpdateInstall {
    if ($script:UpdateState.isGit) {
        if ($ui -and $ui.Result) { $ui.Result.Text = 'Git-репозиторий обновляется через git pull.' }
        if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }
        return
    }
    $checker = Join-Path $PSScriptRoot 'check-update.ps1'
    if (-not (Test-Path -LiteralPath $checker -PathType Leaf)) {
        if ($ui -and $ui.Result) { $ui.Result.Text = 'Скрипт обновления не найден.' }
        return
    }
    $script:UpdateState = @{
        state = 'updating'
        current = $script:AppVersion
        latest = $script:UpdateState.latest
        isGit = $false
        message = ''
    }
    if ($ui -and $ui.Result) { $ui.Result.Text = 'Скачиваю и устанавливаю обновление…' }
    Set-TrayUpdateIndicator "GPT to Antigravity $script:AppVersion (обновление…)" 'Обновление…'
    if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }

    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $checker + '"'), '-Force')
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList $argList | Out-Null
}

function Update-AppUpdateCheck {
    if (-not $script:UpdateQuery -or -not $script:UpdateQuery.Process.HasExited) { return }
    $request = $script:UpdateQuery
    $script:UpdateQuery = $null
    $data = $null
    try {
        if ($request.Process.ExitCode -eq 0) {
            $raw = $request.Output.GetAwaiter().GetResult()
            if ($raw) { $data = $raw | ConvertFrom-Json }
        }
    } catch {
        $data = $null
    } finally {
        $request.Process.Dispose()
    }

    if (-not $data) {
        $script:UpdateState = @{ state = 'error'; current = $script:AppVersion; latest = ''; isGit = $script:UpdateState.isGit; message = 'Не удалось проверить обновления.' }
        if ($request.Interactive -and $ui -and $ui.Result) { $ui.Result.Text = 'Не удалось проверить обновления на GitHub.' }
        if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }
        if ($request.FromTray) {
            $null = [Windows.MessageBox]::Show('Не удалось проверить обновления на GitHub.', 'Обновление GPT to Antigravity', 'OK', 'Warning')
        }
        return
    }

    $current = if ($data.local) { [string]$data.local } else { $script:AppVersion }
    $remote = [string]$data.remote
    $isGit = [bool]$data.isGit
    $available = [bool]$data.updateAvailable
    if (-not $available -and $remote -and (Test-SwitcherRemoteNewer $current $remote)) {
        $available = $true
    }

    if ($available) {
        $script:UpdateState = @{ state = 'available'; current = $current; latest = $remote; isGit = $isGit; message = '' }
        $menuLabel = if ($isGit) { 'Проверить обновления' } else { "Обновить до $remote" }
        Set-TrayUpdateIndicator "GPT to Antigravity $current (есть $remote)" $menuLabel
        if ($request.Interactive -and $ui -and $ui.Result) {
            $ui.Result.Text = if ($isGit) { "Доступна версия $remote. Обнови через git pull." } else { "Доступно обновление: $remote." }
        }
        if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }
        if ($request.FromTray) {
            if ($isGit) {
                $null = [Windows.MessageBox]::Show("Доступна версия $remote (текущая $current). Это Git-репозиторий — обнови через git pull.", 'Обновление GPT to Antigravity', 'OK', 'Information')
            } else {
                $answer = [Windows.MessageBox]::Show("Доступна новая версия $remote (текущая $current). Обновить Switcher сейчас?", 'Обновление GPT to Antigravity', 'YesNo', 'Question')
                if ($answer -eq 'Yes') { Start-UpdateInstall }
            }
        }
        return
    }

    $script:UpdateState = @{ state = 'upToDate'; current = $current; latest = $remote; isGit = $isGit; message = '' }
    Set-TrayUpdateIndicator "GPT to Antigravity $current" 'Проверить обновления'
    if ($request.Interactive -and $ui -and $ui.Result) {
        $ui.Result.Text = "Установлена актуальная версия ($current)."
    }
    if (Get-Command Publish-WebState -ErrorAction SilentlyContinue) { Publish-WebState }
    if ($request.FromTray) {
        $null = [Windows.MessageBox]::Show("Установлена актуальная версия ($current).", 'Обновление GPT to Antigravity', 'OK', 'Information')
    }
}
