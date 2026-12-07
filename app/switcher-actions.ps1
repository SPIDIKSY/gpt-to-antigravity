$script:AntigravityGatewayEnvVars = @(
    'AGY_LLM_GATEWAY_URL',
    'AGY_LLM_GATEWAY_WIRE_PROTOCOL',
    'AGY_LLM_GATEWAY_MODELS',
    'AGY_LLM_GATEWAY_EXTRA_MODELS'
)

. (Join-Path $PSScriptRoot 'switcher-antigravity.ps1')

function Clear-GlobalAntigravityGatewayEnv {
    $cleared = @()
    foreach ($name in $script:AntigravityGatewayEnvVars) {
        if ($null -ne [Environment]::GetEnvironmentVariable($name, 'User')) {
            [Environment]::SetEnvironmentVariable($name, $null, 'User')
            $cleared += $name
        }
        if ($null -ne [Environment]::GetEnvironmentVariable($name, 'Process')) {
            [Environment]::SetEnvironmentVariable($name, $null, 'Process')
        }
    }
    return @($cleared)
}

function Get-SwitcherProfiles {
    $file = Join-Path $PSScriptRoot 'profiles.json'
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
        $file = Join-Path $script:Root 'profiles.example.json'
    }
    Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Get-CcgpProfiles {
    $listing = Invoke-CcgpCapture '--profile list --json' | ConvertFrom-Json
    if ($listing.PSObject.Properties['profiles']) { $listing = $listing.profiles }
    $listing | Where-Object { $_.name -match '\A[a-zA-Z0-9][a-zA-Z0-9_-]*\z' }
}

function Get-PreferredAntigravityProfile {
    $selected = $script:GeminiProfiles | Where-Object {
        $_.id -eq 'gemini-2' -or $_.userDataDir -match 'antigravity_ru_profile[\\/]?$'
    } | Select-Object -First 1
    if (-not $selected) {
        $selected = $script:GeminiProfiles | Select-Object -First 1
    }
    if (-not $selected) { throw 'Папка данных Antigravity не настроена.' }

    $configuredDir = [Environment]::ExpandEnvironmentVariables([string]$selected.userDataDir)
    $defaultDir = Join-Path $env:APPDATA 'Antigravity'
    $runningDir = Get-RunningAntigravityDataDir $defaultDir
    $resolvedDir = Resolve-AntigravityDataDir -ConfiguredDataDir $configuredDir -DefaultDataDir $defaultDir -RunningDataDir $runningDir
    if ($resolvedDir -ine $configuredDir) {
        $cloned = [pscustomobject]@{
            id = $selected.id
            name = $selected.name
            userDataDir = $resolvedDir
            executable = $selected.executable
            mode = $selected.mode
        }
        if ($selected.PSObject.Properties['extraArgs']) {
            $cloned | Add-Member -NotePropertyName extraArgs -NotePropertyValue $selected.extraArgs
        }
        if ($selected.PSObject.Properties['args']) {
            $cloned | Add-Member -NotePropertyName args -NotePropertyValue $selected.args
        }
        return $cloned
    }
    $selected
}

function Get-AntigravityInstall([string]$PreferredExecutable = '') {
    $preferredFull = ''
    if ($PreferredExecutable) {
        $expanded = [Environment]::ExpandEnvironmentVariables($PreferredExecutable)
        if ($expanded -and [IO.Path]::IsPathRooted($expanded) -and (Test-Path -LiteralPath $expanded -PathType Leaf)) {
            $preferredFull = [IO.Path]::GetFullPath($expanded)
        }
    }

    $candidate = Get-AntigravityCandidates | ForEach-Object {
        $exe = Get-Item -LiteralPath $_
        [pscustomobject]@{
            Path = $exe.FullName
            Version = [Version]::new($exe.VersionInfo.FileMajorPart, $exe.VersionInfo.FileMinorPart, $exe.VersionInfo.FileBuildPart, $exe.VersionInfo.FilePrivatePart)
        }
    } | Sort-Object `
        @{ Expression = { $_.Version }; Descending = $true }, `
        @{ Expression = { if ($preferredFull -and $_.Path -ieq $preferredFull) { 1 } else { 0 } }; Descending = $true }, `
        @{ Expression = { if ($_.Path -match '[\\/]Programs[\\/]antigravity[\\/]Antigravity\.exe$') { 1 } else { 0 } }; Descending = $true } |
        Select-Object -First 1
    if (!$candidate) { throw 'Установка Antigravity не найдена.' }
    $candidate
}

function Close-AntigravityWindows([string]$DataDirectory = '') {
    $paths = @(Get-AntigravityCandidates)
    $windows = @(Get-Process -Name Antigravity -ErrorAction SilentlyContinue | Where-Object {
        $_.MainWindowHandle -ne 0 -and $paths -contains $_.Path
    })
    if ($DataDirectory -and $windows.Count -gt 0) {
        $targetDir = $DataDirectory.TrimEnd('\', '/')
        $defaultDir = Join-Path $env:APPDATA 'Antigravity'
        $cmdByPid = @{}
        try {
            Get-CimInstance Win32_Process -Filter "Name='Antigravity.exe'" -ErrorAction SilentlyContinue | ForEach-Object {
                $cmdByPid[[int]$_.ProcessId] = [string]$_.CommandLine
            }
        } catch {
            Write-Verbose 'Unable to query Antigravity process command lines.'
        }
        $windows = @($windows | Where-Object {
            if (-not $cmdByPid.ContainsKey([int]$_.Id)) { return $true }
            $procDir = Get-AntigravityProcessUserDataDir $cmdByPid[[int]$_.Id] $defaultDir
            $procDir -ieq $targetDir
        })
    }
    foreach ($process in $windows) {
        if (!$process.HasExited) { $null = $process.CloseMainWindow() }
    }
    $deadline = [DateTime]::UtcNow.AddSeconds(6)
    foreach ($process in $windows) {
        $remaining = [Math]::Max(0, [int]($deadline - [DateTime]::UtcNow).TotalMilliseconds)
        if (!$process.HasExited -and !$process.WaitForExit($remaining)) {
            throw 'Antigravity ещё закрывается. Завершите диалог в старом окне и повторите.'
        }
    }
}

function Get-AntigravityDataDirectory($Profile) {
    $directory = [Environment]::ExpandEnvironmentVariables([string]$Profile.userDataDir)
    if (![IO.Path]::IsPathRooted($directory) -or $directory.Contains('"')) {
        throw 'У профиля должен быть полный путь к папке данных.'
    }
    $fullPath = [IO.Path]::GetFullPath($directory).TrimEnd('\', '/')
    if ($fullPath -match '^[a-zA-Z]:$') { throw 'Выберите папку данных внутри диска.' }
    $fullPath
}

function Start-AntigravityProfile($Profile, [string]$Account) {
    if ($Account -and $Account -notmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]*\z') {
        throw 'Недопустимое имя подключения ccgp.'
    }
    $install = Get-AntigravityInstall ([string]$Profile.executable)
    $dataDirectory = Get-AntigravityDataDirectory $Profile
    if ($Account) { $null = Get-BridgeModels }
    $null = Clear-GlobalAntigravityGatewayEnv
    Close-AntigravityWindows $dataDirectory

    $extraArgs = @()
    if ($Profile.PSObject.Properties['extraArgs'] -and $Profile.extraArgs) {
        $extraArgs = if ($Profile.extraArgs -is [string]) { @($Profile.extraArgs) } else { @($Profile.extraArgs) }
    } elseif ($Profile.PSObject.Properties['args'] -and $Profile.args) {
        $extraArgs = if ($Profile.args -is [string]) { @($Profile.args) } else { @($Profile.args) }
    }

    $launch = New-Object System.Diagnostics.ProcessStartInfo
    $launch.FileName = $install.Path
    $launch.Arguments = Get-AntigravityLaunchArguments -DataDirectory $dataDirectory -ExtraArgs $extraArgs
    $launch.UseShellExecute = $false
    foreach ($name in $script:AntigravityGatewayEnvVars) {
        $launch.EnvironmentVariables.Remove($name)
    }
    if ($Account) {
        $route = Join-Path $script:Root 'runtime\antigravity-route.json'
        $routeData = @{ profile = $Account } | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($route, $routeData, [Text.UTF8Encoding]::new($false))
        $launch.EnvironmentVariables['AGY_LLM_GATEWAY_URL'] = "http://127.0.0.1:$script:AgyBridgePort"
        $launch.EnvironmentVariables['AGY_LLM_GATEWAY_WIRE_PROTOCOL'] = 'openai'
    }
    [Diagnostics.Process]::Start($launch).Dispose()
    $install
}

function Start-BridgeLauncher {
    if ($script:BridgeProcess -and !$script:BridgeProcess.HasExited) { return }
    if ($script:BridgeProcess) { $script:BridgeProcess.Dispose() }
    $script:BridgeProcess = $null
    $node = (Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $bridge = Join-Path $script:Root 'app\bridges\start.cjs'
    $script:BridgeProcess = Start-Process -FilePath $node -WorkingDirectory $script:Root -ArgumentList ('"' + $bridge + '"') -WindowStyle Hidden -PassThru
}

function Test-LocalPort([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $task = $client.ConnectAsync('127.0.0.1', $Port)
        return $task.Wait(200) -and $client.Connected
    } catch { return $false } finally { $client.Dispose() }
}

function Get-BridgeModels {
    if (!(Test-LocalPort $script:AgyBridgePort)) {
        throw 'Мост Antigravity не ответил. Нажмите «Запустить мосты» и повторите.'
    }
    try {
        $reply = Invoke-RestMethod -Uri "http://127.0.0.1:$script:AgyBridgePort/v1/models" -TimeoutSec 2
        if (!$reply.data) { throw 'список пуст' }
        $reply.data | ForEach-Object { $_.id }
    } catch { throw 'Мост Antigravity не вернул модели. Проверьте состояние мостов.' }
}

function Get-SwitcherStatus {
    $services = [ordered]@{ ccgp = $script:Ports.ccgp; 'Мост Claude' = $script:Ports.claude; 'Мост GPT' = $script:AgyBridgePort }
    $checks = foreach ($service in $services.GetEnumerator()) {
        $state = if (Test-LocalPort $service.Value) { 'работает' } else { 'нет соединения' }
        "$($service.Key) — $state"
    }
    $checks -join '   |   '
}

function Test-SwitcherProcessCommandLine([string]$CommandLine, [string]$SwitcherScriptPath) {
    if (-not $CommandLine -or -not $SwitcherScriptPath) { return $false }
    if ($CommandLine -match '(?i)(?:^|\s)-Check(?:\s|$)') { return $false }
    $normCmd = $CommandLine.Replace('/', '\')
    $normScript = $SwitcherScriptPath.Replace('/', '\')
    $escaped = [regex]::Escape($normScript)
    return ($normCmd -match "(?i)(?:^|[\s""'])$escaped(?:[\s""']|$)")
}

function Stop-SwitcherProcess([string]$RootDir, [int]$GracefulWaitMs = 2000, [int]$ForceWaitMs = 3000) {
    if (-not $RootDir -or -not (Get-Command Get-CimInstance -ErrorAction SilentlyContinue)) { return @() }
    $switcherPath = [IO.Path]::Combine($RootDir, 'app', 'switcher.ps1')
    $matchedPids = @(
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue | Where-Object {
            $_.ProcessId -ne $PID -and (Test-SwitcherProcessCommandLine ([string]$_.CommandLine) $switcherPath)
        } | ForEach-Object { [int]$_.ProcessId }
    )
    if (-not $matchedPids.Count) { return @() }

    $procs = New-Object System.Collections.Generic.List[System.Diagnostics.Process]
    try {
        foreach ($procId in $matchedPids) {
            try { $procs.Add([Diagnostics.Process]::GetProcessById($procId)) } catch { $null = $null }
        }
        if (-not $procs.Count) { return @() }

        [Threading.EventWaitHandle]$exitEvent = $null
        if ([Threading.EventWaitHandle]::TryOpenExisting('Local\GPTGeminiSwitcher.Exit', [ref]$exitEvent)) {
            try { $null = $exitEvent.Set() } finally { $exitEvent.Dispose() }
            $graceDeadline = [DateTime]::UtcNow.AddMilliseconds($GracefulWaitMs)
            foreach ($proc in $procs) {
                $remaining = [Math]::Max(0, [int]($graceDeadline - [DateTime]::UtcNow).TotalMilliseconds)
                if (-not $proc.HasExited) { $null = $proc.WaitForExit($remaining) }
            }
        }

        $forceDeadline = [DateTime]::UtcNow.AddMilliseconds($ForceWaitMs)
        foreach ($proc in $procs) {
            if (-not $proc.HasExited) {
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                $remaining = [Math]::Max(0, [int]($forceDeadline - [DateTime]::UtcNow).TotalMilliseconds)
                if (-not $proc.HasExited) { $null = $proc.WaitForExit($remaining) }
            }
        }
        return @($matchedPids)
    } finally {
        foreach ($proc in $procs) { $proc.Dispose() }
    }
}
