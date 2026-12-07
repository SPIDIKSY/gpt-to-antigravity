$script:AntigravityGatewayEnvVars = @(
    'AGY_LLM_GATEWAY_URL',
    'AGY_LLM_GATEWAY_WIRE_PROTOCOL',
    'AGY_LLM_GATEWAY_MODELS',
    'AGY_LLM_GATEWAY_EXTRA_MODELS'
)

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
    if ($selected) { return $selected }
    $first = $script:GeminiProfiles | Select-Object -First 1
    if (!$first) { throw 'Папка данных Antigravity не настроена.' }
    $ruProfile = Join-Path $env:USERPROFILE '.gemini\antigravity_ru_profile'
    $defaultDataDir = Join-Path $env:APPDATA 'Antigravity'
    if ($first.userDataDir -ieq $defaultDataDir -and (Test-Path -LiteralPath (Join-Path $ruProfile 'User\globalStorage\state.vscdb') -PathType Leaf)) {
        return [pscustomobject]@{
            id = $first.id
            name = $first.name
            userDataDir = $ruProfile
            executable = $first.executable
            mode = $first.mode
        }
    }
    $first
}

function Get-AntigravityCandidates {
    $known = foreach ($folder in 'antigravity','antigravity_ru') {
        Join-Path $env:LOCALAPPDATA "Programs\$folder\Antigravity.exe"
    }
    $custom = foreach ($profile in $script:GeminiProfiles) {
        [Environment]::ExpandEnvironmentVariables([string]$profile.executable)
    }
    @($known) + @($custom) | Where-Object {
        $_ -and [IO.Path]::IsPathRooted($_) -and (Test-Path -LiteralPath $_ -PathType Leaf)
    } | Select-Object -Unique
}

function Get-AntigravityInstall {
    $candidate = Get-AntigravityCandidates | ForEach-Object {
        $exe = Get-Item -LiteralPath $_
        [pscustomobject]@{
            Path = $exe.FullName
            Version = [Version]::new($exe.VersionInfo.FileMajorPart, $exe.VersionInfo.FileMinorPart, $exe.VersionInfo.FileBuildPart, $exe.VersionInfo.FilePrivatePart)
        }
    } | Sort-Object Version -Descending | Select-Object -First 1
    if (!$candidate) { throw 'Установка Antigravity не найдена.' }
    $candidate
}

function Close-AntigravityWindows {
    $paths = @(Get-AntigravityCandidates)
    $windows = @(Get-Process -Name Antigravity -ErrorAction SilentlyContinue | Where-Object {
        $_.MainWindowHandle -ne 0 -and $paths -contains $_.Path
    })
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

function Get-AntigravityLaunchArguments([string]$DataDirectory) {
    $argsList = New-Object System.Collections.Generic.List[string]
    $argsList.Add('--lang=ru')
    $argsList.Add('--user-data-dir="' + $DataDirectory + '"')
    $prismDir = Join-Path $env:USERPROFILE '.gemini\config\plugins\obsidian-prism'
    $hasPrism = (Test-Path -LiteralPath (Join-Path $prismDir 'plugin.json') -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $prismDir 'config.json') -PathType Leaf)
    if ($hasPrism) {
        $argsList.Add('--remote-debugging-port=0')
    }
    return ($argsList -join ' ')
}

function Start-AntigravityProfile($Profile, [string]$Account) {
    if ($Account -and $Account -notmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]*\z') {
        throw 'Недопустимое имя подключения ccgp.'
    }
    $install = Get-AntigravityInstall
    $dataDirectory = Get-AntigravityDataDirectory $Profile
    if ($Account) { $null = Get-BridgeModels }
    $null = Clear-GlobalAntigravityGatewayEnv
    Close-AntigravityWindows

    $launch = New-Object System.Diagnostics.ProcessStartInfo
    $launch.FileName = $install.Path
    $launch.Arguments = Get-AntigravityLaunchArguments $dataDirectory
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
