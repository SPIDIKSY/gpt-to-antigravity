$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$script:AssertionCount = 0

function Assert-True([bool]$Condition, [string]$Message) {
    $script:AssertionCount++
    if (-not $Condition) {
        throw "Assertion failed: $Message"
    }
}

function Assert-Equal([string]$Actual, [string]$Expected, [string]$Message) {
    $script:AssertionCount++
    if ($Actual -ne $Expected) {
        throw "Assertion failed ($Message): expected [$Expected], got [$Actual]"
    }
}

function Count-Matches([string]$Text, [string]$Pattern) {
    return [regex]::Matches($Text, $Pattern).Count
}

function New-TempDir([string]$Base, [string]$Name) {
    $path = [IO.Path]::Combine($Base, $Name)
    $null = New-Item -ItemType Directory -Force -Path $path
    return $path
}

function New-StateFile([string]$ProfileDir, [datetime]$UtcTime) {
    $dir = [IO.Path]::Combine($ProfileDir, 'User', 'globalStorage')
    $null = New-Item -ItemType Directory -Force -Path $dir
    $file = [IO.Path]::Combine($dir, 'state.vscdb')
    [IO.File]::WriteAllText($file, 'stub', [Text.UTF8Encoding]::new($false))
    [IO.File]::SetLastWriteTimeUtc($file, $UtcTime)
    return $file
}

# 1. AST syntax check for all PowerShell scripts
$psFiles = Get-ChildItem -LiteralPath $repoRoot -Recurse -Filter '*.ps1' -File | Where-Object {
    $_.FullName -notmatch '([\\/])(runtime|node_modules|\.git)\1'
}
$syntaxCount = 0
foreach ($file in $psFiles) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    $syntaxCount++
    if ($errors -and $errors.Count -gt 0) {
        $first = $errors[0]
        throw "Syntax error in $($file.FullName):$($first.Extent.StartLineNumber):$($first.Extent.StartColumnNumber): $($first.Message)"
    }
}
Assert-True ($syntaxCount -ge 10) "Expected at least 10 .ps1 files, got $syntaxCount"

# 2. Unit tests for Antigravity launch, profile, switcher process, and update helpers
. ([IO.Path]::Combine($repoRoot, 'app', 'switcher-actions.ps1'))
. ([IO.Path]::Combine($repoRoot, 'app', 'switcher-update.ps1'))

$tempRoot = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'gpt-agy-test-' + [Guid]::NewGuid().ToString('N'))
$prevCdpEnv = $env:SWITCHER_ANTIGRAVITY_CDP
$null = New-Item -ItemType Directory -Force -Path $tempRoot

try {
    $env:SWITCHER_ANTIGRAVITY_CDP = $null
    $dataDir = 'C:\Users\demo\.gemini\antigravity_ru_profile'

    # Without Prism
    $homeNoPrism = New-TempDir $tempRoot 'home-no-prism'
    $argsNoPrism = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homeNoPrism
    Assert-True ($argsNoPrism.Contains('--lang=ru')) 'Default args should contain --lang=ru'
    Assert-True ($argsNoPrism.Contains('--user-data-dir="C:\Users\demo\.gemini\antigravity_ru_profile"')) 'Default args should contain --user-data-dir'
    Assert-True (-not $argsNoPrism.Contains('--remote-debugging-port')) 'Without Prism, --remote-debugging-port should be omitted'

    # With Prism plugin.json only
    $homePluginJson = New-TempDir $tempRoot 'home-plugin-json'
    $prismDir1 = New-TempDir $homePluginJson ([IO.Path]::Combine('.gemini', 'config', 'plugins', 'obsidian-prism'))
    [IO.File]::WriteAllText([IO.Path]::Combine($prismDir1, 'plugin.json'), '{}', [Text.UTF8Encoding]::new($false))
    $argsPlugin = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homePluginJson
    Assert-True ($argsPlugin.Contains('--remote-debugging-port=0')) 'With plugin.json, --remote-debugging-port=0 should be added'

    # With Prism config.json only
    $homeConfigJson = New-TempDir $tempRoot 'home-config-json'
    $prismDir2 = New-TempDir $homeConfigJson ([IO.Path]::Combine('.gemini', 'config', 'plugins', 'obsidian-prism'))
    [IO.File]::WriteAllText([IO.Path]::Combine($prismDir2, 'config.json'), '{}', [Text.UTF8Encoding]::new($false))
    $argsConfig = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homeConfigJson
    Assert-True ($argsConfig.Contains('--remote-debugging-port=0')) 'With config.json, --remote-debugging-port=0 should be added'

    # Disabled in global .gemini/config/config.json
    $globalCfgPath = [IO.Path]::Combine($homePluginJson, '.gemini', 'config', 'config.json')
    [IO.File]::WriteAllText($globalCfgPath, '{"plugins":{"obsidian-prism":{"enabled":false}}}', [Text.UTF8Encoding]::new($false))
    $argsDisabled = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homePluginJson
    Assert-True (-not $argsDisabled.Contains('--remote-debugging-port')) 'Disabled obsidian-prism in config.json should suppress CDP port'

    # Enabled in global .gemini/config/config.json
    [IO.File]::WriteAllText($globalCfgPath, '{"plugins":{"obsidian-prism":{"enabled":true}}}', [Text.UTF8Encoding]::new($false))
    $argsEnabled = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homePluginJson
    Assert-True ($argsEnabled.Contains('--remote-debugging-port=0')) 'Enabled obsidian-prism in config.json should add CDP port'

    # Corrupt global config.json falls back to installed=true
    [IO.File]::WriteAllText($globalCfgPath, '{broken json', [Text.UTF8Encoding]::new($false))
    $argsCorrupt = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homePluginJson
    Assert-True ($argsCorrupt.Contains('--remote-debugging-port=0')) 'Corrupt global config.json should still enable CDP when plugin files exist'

    # Deduplication of ExtraArgs
    $dedupEq = Get-AntigravityLaunchArguments -DataDirectory $dataDir -ExtraArgs @('--remote-debugging-port=9222') -UserProfile $homePluginJson
    Assert-Equal ([string](Count-Matches $dedupEq '--remote-debugging-port')) '1' 'Should not duplicate --remote-debugging-port=9222'
    Assert-True ($dedupEq.Contains('--remote-debugging-port=9222')) 'Should preserve custom port 9222'

    $dedupSp = Get-AntigravityLaunchArguments -DataDirectory $dataDir -ExtraArgs @('--remote-debugging-port 9222') -UserProfile $homePluginJson
    Assert-Equal ([string](Count-Matches $dedupSp '--remote-debugging-port')) '1' 'Should not duplicate space-separated --remote-debugging-port'

    $dedupZero = Get-AntigravityLaunchArguments -DataDirectory $dataDir -ExtraArgs @('--remote-debugging-port=0') -UserProfile $homePluginJson
    Assert-Equal ([string](Count-Matches $dedupZero '--remote-debugging-port')) '1' 'Should not duplicate --remote-debugging-port=0'

    $dedupLang = Get-AntigravityLaunchArguments -DataDirectory $dataDir -ExtraArgs @('--lang=en', '--user-data-dir="X"') -UserProfile $homeNoPrism
    Assert-Equal ([string](Count-Matches $dedupLang '--lang')) '1' 'Should not duplicate --lang'
    Assert-Equal ([string](Count-Matches $dedupLang '--user-data-dir')) '1' 'Should not duplicate --user-data-dir'
    Assert-True ($dedupLang.Contains('--lang=en')) 'Should preserve custom --lang=en'

    # Overrides via settings.json and env var
    $settingsFile = [IO.Path]::Combine($tempRoot, 'settings.json')
    [IO.File]::WriteAllText($settingsFile, '{"antigravityCdp":"off"}', [Text.UTF8Encoding]::new($false))
    $argsCfgOff = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homePluginJson -SettingsPath $settingsFile
    Assert-True (-not $argsCfgOff.Contains('--remote-debugging-port')) 'settings.json antigravityCdp=off should suppress CDP flag'

    [IO.File]::WriteAllText($settingsFile, '{"antigravityCdp":"on"}', [Text.UTF8Encoding]::new($false))
    $argsCfgOn = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homeNoPrism -SettingsPath $settingsFile
    Assert-True ($argsCfgOn.Contains('--remote-debugging-port=0')) 'settings.json antigravityCdp=on should force CDP flag'

    $env:SWITCHER_ANTIGRAVITY_CDP = 'off'
    $argsEnvOff = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homePluginJson -SettingsPath $settingsFile
    Assert-True (-not $argsEnvOff.Contains('--remote-debugging-port')) 'Env SWITCHER_ANTIGRAVITY_CDP=off should override settings.json=on'

    $env:SWITCHER_ANTIGRAVITY_CDP = 'on'
    $argsEnvOn = Get-AntigravityLaunchArguments -DataDirectory $dataDir -UserProfile $homeNoPrism
    Assert-True ($argsEnvOn.Contains('--remote-debugging-port=0')) 'Env SWITCHER_ANTIGRAVITY_CDP=on should force CDP flag'
    $env:SWITCHER_ANTIGRAVITY_CDP = $null

    # CommandLine parsing
    Assert-Equal (Get-AntigravityProcessUserDataDir '"Antigravity.exe" --lang=ru --user-data-dir="C:\My Dir\AG"' 'C:\Default') 'C:\My Dir\AG' 'Quoted --user-data-dir='
    Assert-Equal (Get-AntigravityProcessUserDataDir 'Antigravity.exe --user-data-dir=C:\Dir\AG\' 'C:\Default') 'C:\Dir\AG' 'Unquoted --user-data-dir='
    Assert-Equal (Get-AntigravityProcessUserDataDir 'Antigravity.exe --user-data-dir "C:\Space Dir\AG"' 'C:\Default') 'C:\Space Dir\AG' 'Space-separated --user-data-dir'
    Assert-Equal (Get-AntigravityProcessUserDataDir 'Antigravity.exe --remote-debugging-port=0' 'C:\Default\') 'C:\Default' 'Fallback when flag missing'

    # Profile path resolution
    $profRoot = New-TempDir $tempRoot 'profiles'
    $defOnlyRu = New-TempDir $profRoot 'def-only-ru'
    $ruOnlyRu = New-TempDir $profRoot 'ru-only-ru'
    $null = New-StateFile $ruOnlyRu ([datetime]::UtcNow)
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $defOnlyRu -DefaultDataDir $defOnlyRu -RuProfileDir $ruOnlyRu) $ruOnlyRu 'Default configured + only RU exists -> picks RU'

    $defBoth = New-TempDir $profRoot 'def-both'
    $ruBoth = New-TempDir $profRoot 'ru-both'
    $tOld = [datetime]::UtcNow.AddHours(-2)
    $tNew = [datetime]::UtcNow.AddHours(-1)
    $null = New-StateFile $defBoth $tNew
    $null = New-StateFile $ruBoth $tOld
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $defBoth -DefaultDataDir $defBoth -RuProfileDir $ruBoth) $defBoth 'Both exist, default newer -> stays default'
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $defBoth -DefaultDataDir $defBoth -RuProfileDir $ruBoth -RunningDataDir $ruBoth) $ruBoth 'Running RU overrides newer default'

    $null = New-StateFile $ruBoth ([datetime]::UtcNow)
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $defBoth -DefaultDataDir $defBoth -RuProfileDir $ruBoth) $ruBoth 'Both exist, RU newer -> picks RU'
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $defBoth -DefaultDataDir $defBoth -RuProfileDir $ruBoth -RunningDataDir $defBoth) $defBoth 'Running default overrides newer RU'

    $customDir = [IO.Path]::Combine($profRoot, 'custom-explicit')
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $customDir -DefaultDataDir $defBoth -RuProfileDir $ruBoth) $customDir 'Custom explicit dir preserved'

    $ruMissing = [IO.Path]::Combine($profRoot, 'ru-missing')
    Assert-Equal (Resolve-AntigravityDataDir -ConfiguredDataDir $ruMissing -DefaultDataDir $defBoth -RuProfileDir $ruMissing) $defBoth 'Missing RU falls back to existing default'

    # Candidate resolution & deduplication
    $localApp = New-TempDir $tempRoot 'localapp'
    $stdExeDir = New-TempDir $localApp ([IO.Path]::Combine('Programs', 'antigravity'))
    $stdExe = [IO.Path]::Combine($stdExeDir, 'Antigravity.exe')
    [IO.File]::WriteAllText($stdExe, 'exe', [Text.UTF8Encoding]::new($false))
    $missingRuExe = [IO.Path]::Combine($localApp, 'Programs', 'antigravity_ru', 'Antigravity.exe')
    $dupTarget = if ([IO.Path]::DirectorySeparatorChar -eq '\') { $stdExe.ToLowerInvariant() } else { $stdExe }
    $mockProfiles = @(
        [pscustomobject]@{ executable = $dupTarget },
        [pscustomobject]@{ executable = $missingRuExe }
    )
    $candidates = @(Get-AntigravityCandidates -LocalAppData $localApp -Profiles $mockProfiles)
    Assert-Equal ([string]$candidates.Count) '1' 'Missing antigravity_ru skipped and duplicate exe deduplicated'
    Assert-Equal $candidates[0] ([IO.Path]::GetFullPath($stdExe)) 'Candidate should match existing exe'

    # Switcher process command-line matching
    $targetSwitcher = 'C:\Users\demo\AppData\Local\GPT-to-Antigravity\app\switcher.ps1'
    Assert-True (Test-SwitcherProcessCommandLine 'powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Users\demo\AppData\Local\GPT-to-Antigravity\app\switcher.ps1"' $targetSwitcher) 'Should match quoted switcher.ps1 path'
    Assert-True (Test-SwitcherProcessCommandLine 'powershell.exe -File c:/users/demo/appdata/local/gpt-to-antigravity/app/switcher.ps1' $targetSwitcher) 'Should match forward-slash and different-case path'
    Assert-True (-not (Test-SwitcherProcessCommandLine 'powershell.exe -NoProfile -STA -File "C:\Users\demo\AppData\Local\GPT-to-Antigravity\app\switcher.ps1" -Check' $targetSwitcher)) 'Should reject -Check probe process'
    Assert-True (-not (Test-SwitcherProcessCommandLine 'powershell.exe -File "C:\Other\app\switcher.ps1"' $targetSwitcher)) 'Should reject switcher.ps1 from another directory'
    Assert-True (-not (Test-SwitcherProcessCommandLine '"C:\Users\demo\AppData\Local\Programs\antigravity\Antigravity.exe" --remote-debugging-port=0' $targetSwitcher)) 'Should reject Antigravity.exe'
    Assert-True (-not (Test-SwitcherProcessCommandLine 'powershell.exe -NoProfile -Command "Get-Date"' $targetSwitcher)) 'Should reject unrelated powershell.exe'

    # Version reading & semver comparison
    $verRootPkg = New-TempDir $tempRoot 'ver-pkg'
    [IO.File]::WriteAllText([IO.Path]::Combine($verRootPkg, 'package.json'), '{"version":"1.1.6"}', [Text.UTF8Encoding]::new($false))
    Assert-Equal (Get-SwitcherVersion $verRootPkg) 'v1.1.6' 'Get-SwitcherVersion reads package.json'

    $verRootTxt = New-TempDir $tempRoot 'ver-txt'
    $null = New-TempDir $verRootTxt 'runtime'
    [IO.File]::WriteAllText([IO.Path]::Combine($verRootTxt, 'runtime', 'installed-version.txt'), 'v1.1.5', [Text.UTF8Encoding]::new($false))
    Assert-Equal (Get-SwitcherVersion $verRootTxt) 'v1.1.5' 'Get-SwitcherVersion falls back to installed-version.txt'

    Assert-True (Test-SwitcherRemoteNewer 'v1.1.6' 'v1.1.7') 'v1.1.7 should be newer than v1.1.6'
    Assert-True (-not (Test-SwitcherRemoteNewer 'v1.1.6' 'v1.1.6')) 'Same version should not be newer'
    Assert-True (-not (Test-SwitcherRemoteNewer 'v1.1.7' 'v1.1.6')) 'Older remote version should not trigger downgrade'
    Assert-True (Test-SwitcherRemoteNewer '' 'v1.1.6') 'Empty local version should allow update'
    Assert-True (Test-SwitcherRemoteNewer 'abc123' 'def456') 'Different non-semver SHA should be treated as update'
    Assert-True (-not (Test-SwitcherRemoteNewer 'abc123' 'abc123')) 'Identical non-semver SHA should not be treated as update'
} finally {
    $env:SWITCHER_ANTIGRAVITY_CDP = $prevCdpEnv
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Output "PASS: $syntaxCount PowerShell syntax checks, $($script:AssertionCount) unit assertions"
