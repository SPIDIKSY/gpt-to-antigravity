function Get-NormalizedCdpMode([object]$Value) {
    if ($null -eq $Value) { return '' }
    if ($Value -is [bool]) {
        if ($Value) { return 'on' }
        return 'off'
    }
    $text = ([string]$Value).Trim().ToLowerInvariant()
    switch ($text) {
        'off' { return 'off' }
        'false' { return 'off' }
        'no' { return 'off' }
        'disable' { return 'off' }
        'disabled' { return 'off' }
        'on' { return 'on' }
        'true' { return 'on' }
        'yes' { return 'on' }
        'enable' { return 'on' }
        'enabled' { return 'on' }
        'auto' { return 'auto' }
        default { return '' }
    }
}

function Get-AntigravityCdpSetting([string]$SettingsPath = '') {
    $envMode = Get-NormalizedCdpMode $env:SWITCHER_ANTIGRAVITY_CDP
    if ($envMode) { return $envMode }

    $resolvedPath = $SettingsPath
    if (-not $resolvedPath -and $script:Root) {
        $resolvedPath = [IO.Path]::Combine($script:Root, 'runtime', 'settings.json')
    }
    if ($resolvedPath -and (Test-Path -LiteralPath $resolvedPath -PathType Leaf)) {
        try {
            $data = Get-Content -LiteralPath $resolvedPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($data -and $data.PSObject.Properties['antigravityCdp']) {
                $cfgMode = Get-NormalizedCdpMode $data.antigravityCdp
                if ($cfgMode) { return $cfgMode }
            }
        } catch {
            Write-Verbose 'Ignoring invalid settings.json while reading antigravityCdp.'
        }
    }
    return 'auto'
}

function Test-ObsidianPrismEnabled([string]$UserProfile = '') {
    $baseDir = $UserProfile
    if (-not $baseDir) { $baseDir = $env:USERPROFILE }
    if (-not $baseDir) { $baseDir = $HOME }
    if (-not $baseDir) { return $false }

    $geminiConfigDir = [IO.Path]::Combine($baseDir, '.gemini', 'config')
    $prismDir = [IO.Path]::Combine($geminiConfigDir, 'plugins', 'obsidian-prism')
    $installed = (Test-Path -LiteralPath ([IO.Path]::Combine($prismDir, 'plugin.json')) -PathType Leaf) -or
        (Test-Path -LiteralPath ([IO.Path]::Combine($prismDir, 'config.json')) -PathType Leaf)
    if (-not $installed) { return $false }

    $globalCfg = [IO.Path]::Combine($geminiConfigDir, 'config.json')
    if (Test-Path -LiteralPath $globalCfg -PathType Leaf) {
        try {
            $cfg = Get-Content -LiteralPath $globalCfg -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cfg -and $cfg.plugins -and $cfg.plugins.PSObject.Properties['obsidian-prism']) {
                $entry = $cfg.plugins.PSObject.Properties['obsidian-prism'].Value
                if ($entry -and $entry.PSObject.Properties['enabled'] -and $null -ne $entry.enabled -and -not [bool]$entry.enabled) {
                    return $false
                }
            }
        } catch {
            Write-Verbose 'Ignoring invalid .gemini/config/config.json while checking obsidian-prism.'
        }
    }
    return $true
}

function Get-AntigravityLaunchArguments(
    [string]$DataDirectory,
    [string[]]$ExtraArgs = @(),
    [string]$UserProfile = '',
    [string]$CdpMode = '',
    [string]$SettingsPath = ''
) {
    $cleanExtra = New-Object System.Collections.Generic.List[string]
    if ($ExtraArgs) {
        foreach ($item in $ExtraArgs) {
            if ($null -eq $item) { continue }
            $trimmed = ([string]$item).Trim()
            if ($trimmed) { $cleanExtra.Add($trimmed) }
        }
    }
    $extraJoined = $cleanExtra -join ' '
    $hasLang = $extraJoined -match '(?i)(?:^|\s)--lang(?:=|\s|$)'
    $hasDataDir = $extraJoined -match '(?i)(?:^|\s)--user-data-dir(?:=|\s|$)'
    $hasCdpPort = $extraJoined -match '(?i)(?:^|\s)--remote-debugging-port(?:=|\s|$)'

    $argsList = New-Object System.Collections.Generic.List[string]
    if (-not $hasLang) {
        $argsList.Add('--lang=ru')
    }
    if ($DataDirectory -and -not $hasDataDir) {
        $argsList.Add('--user-data-dir="' + $DataDirectory + '"')
    }
    foreach ($item in $cleanExtra) {
        $argsList.Add($item)
    }

    $effectiveCdp = Get-NormalizedCdpMode $CdpMode
    if (-not $effectiveCdp) {
        $effectiveCdp = Get-AntigravityCdpSetting $SettingsPath
    }
    if (-not $hasCdpPort) {
        if ($effectiveCdp -eq 'on' -or ($effectiveCdp -eq 'auto' -and (Test-ObsidianPrismEnabled $UserProfile))) {
            $argsList.Add('--remote-debugging-port=0')
        }
    }
    return ($argsList -join ' ')
}

function Get-AntigravityProcessUserDataDir([string]$CommandLine, [string]$DefaultDataDir = '') {
    if ($CommandLine) {
        if ($CommandLine -match '(?i)(?:^|\s)--user-data-dir="([^"]+)"') {
            return $Matches[1].TrimEnd('\', '/')
        }
        if ($CommandLine -match '(?i)(?:^|\s)--user-data-dir=([^\s"]+)') {
            return $Matches[1].TrimEnd('\', '/')
        }
        if ($CommandLine -match '(?i)(?:^|\s)--user-data-dir\s+"([^"]+)"') {
            return $Matches[1].TrimEnd('\', '/')
        }
        if ($CommandLine -match '(?i)(?:^|\s)--user-data-dir\s+([^\s"-][^\s"]*)') {
            return $Matches[1].TrimEnd('\', '/')
        }
    }
    return ([string]$DefaultDataDir).TrimEnd('\', '/')
}

function Get-RunningAntigravityDataDir([string]$DefaultDataDir = '') {
    if (-not (Get-Command Get-CimInstance -ErrorAction SilentlyContinue)) { return '' }
    try {
        $procs = Get-CimInstance Win32_Process -Filter "Name='Antigravity.exe'" -ErrorAction SilentlyContinue
        foreach ($proc in $procs) {
            $cmd = [string]$proc.CommandLine
            if ($cmd -match '(?i)(?:^|\s)(?:--type=|--import=)') { continue }
            return (Get-AntigravityProcessUserDataDir $cmd $DefaultDataDir)
        }
    } catch {
        Write-Verbose 'Unable to query running Antigravity processes.'
    }
    return ''
}

function Compare-AntigravityPath([string]$PathA, [string]$PathB) {
    $normA = ([string]$PathA).TrimEnd('\', '/')
    $normB = ([string]$PathB).TrimEnd('\', '/')
    if (-not $normA -or -not $normB) { return $false }
    $comparison = if ([IO.Path]::DirectorySeparatorChar -eq '\') {
        [StringComparison]::OrdinalIgnoreCase
    } else {
        [StringComparison]::Ordinal
    }
    return [string]::Equals($normA, $normB, $comparison)
}

function Resolve-AntigravityDataDir(
    [string]$ConfiguredDataDir,
    [string]$DefaultDataDir = '',
    [string]$RuProfileDir = '',
    [string]$RunningDataDir = ''
) {
    if (-not $DefaultDataDir -and $env:APPDATA) {
        $DefaultDataDir = [IO.Path]::Combine($env:APPDATA, 'Antigravity')
    }
    if (-not $RuProfileDir) {
        $baseDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
        if ($baseDir) {
            $RuProfileDir = [IO.Path]::Combine($baseDir, '.gemini', 'antigravity_ru_profile')
        }
    }

    $isDefault = Compare-AntigravityPath $ConfiguredDataDir $DefaultDataDir
    $isRu = Compare-AntigravityPath $ConfiguredDataDir $RuProfileDir
    if (-not $isDefault -and -not $isRu) {
        return $ConfiguredDataDir
    }

    if ($RunningDataDir) {
        if (Compare-AntigravityPath $RunningDataDir $DefaultDataDir) { return $DefaultDataDir }
        if (Compare-AntigravityPath $RunningDataDir $RuProfileDir) { return $RuProfileDir }
    }

    $defaultState = if ($DefaultDataDir) { [IO.Path]::Combine($DefaultDataDir, 'User', 'globalStorage', 'state.vscdb') } else { '' }
    $ruState = if ($RuProfileDir) { [IO.Path]::Combine($RuProfileDir, 'User', 'globalStorage', 'state.vscdb') } else { '' }
    $hasDefault = $defaultState -and (Test-Path -LiteralPath $defaultState -PathType Leaf)
    $hasRu = $ruState -and (Test-Path -LiteralPath $ruState -PathType Leaf)

    if ($isDefault) {
        if ($hasRu -and -not $hasDefault) { return $RuProfileDir }
        if ($hasRu -and $hasDefault) {
            if ((Get-Item -LiteralPath $ruState).LastWriteTimeUtc -gt (Get-Item -LiteralPath $defaultState).LastWriteTimeUtc) {
                return $RuProfileDir
            }
            return $DefaultDataDir
        }
        return $DefaultDataDir
    }

    if (-not $hasRu -and $hasDefault) { return $DefaultDataDir }
    return $RuProfileDir
}

function Get-AntigravityCandidates([string]$LocalAppData = '', $Profiles = $null) {
    $resolvedLocal = if ($LocalAppData) { $LocalAppData } else { $env:LOCALAPPDATA }
    $resolvedProfiles = if ($null -ne $Profiles) { $Profiles } else { $script:GeminiProfiles }

    $rawPaths = New-Object System.Collections.Generic.List[string]
    if ($resolvedLocal) {
        foreach ($folder in 'antigravity', 'antigravity_ru') {
            $rawPaths.Add([IO.Path]::Combine($resolvedLocal, 'Programs', $folder, 'Antigravity.exe'))
        }
    }
    if ($resolvedProfiles) {
        foreach ($profile in $resolvedProfiles) {
            if (-not $profile) { continue }
            $exe = [string]$profile.executable
            if (-not $exe) { continue }
            $rawPaths.Add([Environment]::ExpandEnvironmentVariables($exe))
        }
    }

    $comparer = if ([IO.Path]::DirectorySeparatorChar -eq '\') {
        [StringComparer]::OrdinalIgnoreCase
    } else {
        [StringComparer]::Ordinal
    }
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' $comparer
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($candidate in $rawPaths) {
        if (-not $candidate -or -not [IO.Path]::IsPathRooted($candidate)) { continue }
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $full = [IO.Path]::GetFullPath($candidate)
        if ($seen.Add($full)) {
            $result.Add($full)
        }
    }
    return @($result)
}
