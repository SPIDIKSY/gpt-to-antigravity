param([switch]$Check)

$ErrorActionPreference = 'Stop'
$script:Root = Split-Path -Parent $PSScriptRoot
$script:BridgeProcess = $null
$script:Login = $null
$script:Accounts = @()
$script:AccountsLoaded = $false
$script:Exiting = $false
$script:Ports = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'switcher-ports.json') -Raw | ConvertFrom-Json
$script:AgyBridgePort = $script:Ports.antigravity
. (Join-Path $PSScriptRoot 'switcher-actions.ps1')
. (Join-Path $PSScriptRoot 'switcher-accounts.ps1')
. (Join-Path $PSScriptRoot 'switcher-tabs.ps1')
. (Join-Path $PSScriptRoot 'switcher-webview.ps1')
. (Join-Path $PSScriptRoot 'switcher-quota.ps1')
. (Join-Path $PSScriptRoot 'switcher-desktop.ps1')
. (Join-Path $PSScriptRoot 'switcher-update.ps1')

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

function Invoke-WindowAction([scriptblock]$Action) {
    try { & $Action } catch { $ui.Result.Text = $_.Exception.Message }
}

function Update-Status {
    $ui.BridgeStatus.Text = Get-SwitcherStatus
}

function Get-SwitcherSettings {
    $file = Join-Path $script:Root 'runtime\settings.json'
    $autoStart = $true
    $autoUpdate = $true
    $antigravityCdp = $null
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        try {
            $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $data.autoStart) { $autoStart = [bool]$data.autoStart }
            if ($null -ne $data.autoUpdate) { $autoUpdate = [bool]$data.autoUpdate }
            if ($data.PSObject.Properties['antigravityCdp']) { $antigravityCdp = $data.antigravityCdp }
        } catch {
            Write-Verbose 'Ignoring invalid runtime/settings.json.'
        }
    }
    $result = [pscustomobject]@{ autoStart = $autoStart; autoUpdate = $autoUpdate }
    if ($null -ne $antigravityCdp) {
        $result | Add-Member -NotePropertyName antigravityCdp -NotePropertyValue $antigravityCdp
    }
    $result
}

function Set-AutoUpdateSetting([bool]$Enabled) {
    $dir = Join-Path $script:Root 'runtime'
    $null = New-Item -ItemType Directory -Force -Path $dir
    $current = Get-SwitcherSettings
    $payload = @{ autoStart = $current.autoStart; autoUpdate = $Enabled }
    if ($current.PSObject.Properties['antigravityCdp'] -and $null -ne $current.antigravityCdp) {
        $payload.antigravityCdp = $current.antigravityCdp
    }
    $json = $payload | ConvertTo-Json -Compress
    [IO.File]::WriteAllText((Join-Path $dir 'settings.json'), $json, [Text.UTF8Encoding]::new($false))
}

function Show-Switcher {
    $window.Show()
    $window.WindowState = 'Normal'
    $window.Activate() | Out-Null
    Update-Status
    if (!$script:AccountsLoaded) { Update-AccountControls }
    Publish-WebState
}

Initialize-UpdateState $script:Root
$profiles = Get-SwitcherProfiles
$script:GeminiProfiles = @($profiles.gemini | Where-Object { $_ -and $_.name })
$xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'switcher.xaml') -Raw -Encoding UTF8
$window = [Windows.Markup.XamlReader]::Parse($xaml)
$window.Title = "GPT to Antigravity · $script:AppVersion"
$ui = @{}
$controls = 'Pages','BridgeStatus','Result','RefreshStatus','AgyMode','AgyAccountRow','AgyAccount',
    'ApplyAgy','AgyModels','ClaudeAccount','ApplyClaude','OpenDesktop','DesktopGuide','SavedAccounts',
    'SignIn','RefreshAccounts','NewAccountName','AddAccount','CancelSignIn'
foreach ($name in $controls) {
    $element = $window.FindName($name)
    if (!$element) { throw "Элемент окна не найден: $name" }
    $ui[$name] = $element
}
Initialize-SwitcherControls
$window.Add_Closing({
    param($sender, $eventArgs)
    if (!$script:Exiting) {
        $eventArgs.Cancel = $true
        $sender.Hide()
    }
})

if ($Check) {
    $pref = Get-PreferredAntigravityProfile
    $firstPath = Get-AntigravityDataDirectory $pref
    if ($ui.Pages.Items.Count -ne 3 -or $ui.AgyMode.Items.Count -ne 2 -or !$firstPath) {
        throw 'Проверка вкладок и профиля не прошла.'
    }
    $script:Exiting = $true
    $window.Close()
    "WPF tabs: $($ui.Pages.Items.Count); Antigravity modes: $($ui.AgyMode.Items.Count); profile: $($pref.id)"
    return
}

$instanceName = 'Local\GPTGeminiSwitcher'
$created = $false
$activation = New-Object Threading.EventWaitHandle($false, 'AutoReset', "$instanceName.Open")
$shutdown = New-Object Threading.EventWaitHandle($false, 'AutoReset', "$instanceName.Exit")
$instance = New-Object Threading.Mutex($true, $instanceName, [ref]$created)
if (!$created) {
    $null = $activation.Set()
    $instance.Dispose()
    $activation.Dispose()
    $shutdown.Dispose()
    $script:Exiting = $true
    $window.Close()
    return
}

Invoke-WindowAction { $null = Clear-GlobalAntigravityGatewayEnv }
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
Invoke-WindowAction { Initialize-WebSurface }
$menu = New-Object Windows.Forms.ContextMenuStrip
$menu.ShowImageMargin = $false
$menu.ShowCheckMargin = $false
$menu.Font = [Drawing.Font]::new('Segoe UI', 10)
$versionItem = $menu.Items.Add("GPT to Antigravity · $script:AppVersion")
$versionItem.Enabled = $false
$null = $menu.Items.Add('-')
$null = $menu.Items.Add('Открыть Switcher', $null, { Show-Switcher })
$null = $menu.Items.Add('Запустить или проверить мосты', $null, { Invoke-WindowAction { Start-BridgeLauncher } })
$script:TrayUpdateItem = $menu.Items.Add('Проверить обновления', $null, { Invoke-WindowAction { Start-UpdateLookup -Interactive -FromTray } })
$initialSettings = Get-SwitcherSettings
$autoUpdateLabel = if ($initialSettings.autoUpdate) { 'Автопроверка обновлений: вкл' } else { 'Автопроверка обновлений: выкл' }
$autoUpdateMenuItem = $menu.Items.Add($autoUpdateLabel, $null, {
    param($sender, $eventArgs)
    Invoke-WindowAction {
        $next = -not (Get-SwitcherSettings).autoUpdate
        Set-AutoUpdateSetting $next
        $sender.Text = if ($next) { 'Автопроверка обновлений: вкл' } else { 'Автопроверка обновлений: выкл' }
        $ui.Result.Text = if ($next) { 'Автопроверка обновлений включена.' } else { 'Автопроверка обновлений отключена.' }
    }
})
$null = $autoUpdateMenuItem
$null = $menu.Items.Add('-')
$null = $menu.Items.Add('Закрыть Switcher', $null, {
    $script:Exiting = $true
    $app.Shutdown()
})
$tray = New-Object Windows.Forms.NotifyIcon
$trayIcon = [Drawing.Icon]::new((Join-Path $PSScriptRoot 'switcher.ico'))
$tray.Icon = $trayIcon
$script:TrayIconRef = $tray
$tray.Text = ("GPT to Antigravity $script:AppVersion").Substring(0, [Math]::Min(63, ("GPT to Antigravity $script:AppVersion").Length))
$tray.ContextMenuStrip = $menu
$tray.Add_DoubleClick({ Show-Switcher })

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
    if ($shutdown.WaitOne(0)) {
        $script:Exiting = $true
        $app.Shutdown()
        return
    }
    if ($activation.WaitOne(0)) { Show-Switcher }
    Invoke-WindowAction { Update-AccountLogin; Update-GptQuota; Update-AppUpdateCheck }
    Publish-WebState
    if ($script:BridgeProcess -and $script:BridgeProcess.HasExited) {
        $exitCode = $script:BridgeProcess.ExitCode
        $script:BridgeProcess.Dispose()
        $script:BridgeProcess = $null
        if ($exitCode -ne 0) { $ui.Result.Text = 'Мосты не запустились. Подробности в runtime/logs/startup.log.' }
        if ($window.IsVisible) { Update-Status }
    }
})
try {
    $tray.Visible = $true
    $timer.Start()
    Invoke-WindowAction { Start-BridgeLauncher }
    if ((Get-SwitcherSettings).autoUpdate) { Invoke-WindowAction { Start-UpdateLookup } }
    $null = $app.Run()
} finally {
    $timer.Stop()
    $tray.Dispose()
    $trayIcon.Dispose()
    $menu.Dispose()
    if ($script:WebView) { $script:WebView.Dispose() }
    if ($script:BridgeProcess) { $script:BridgeProcess.Dispose() }
    if ($script:UpdateQuery -and $script:UpdateQuery.Process) { $script:UpdateQuery.Process.Dispose() }
    Close-AccountLogin
    $instance.ReleaseMutex()
    $instance.Dispose()
    $activation.Dispose()
    $shutdown.Dispose()
}
