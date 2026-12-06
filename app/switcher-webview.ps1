$script:WebSource = 'https://switcher.local/index.html'
$script:WebReady = $false
$script:WebState = ''
$script:ClearNewName = $false
$script:ClearGoogleName = $false

function Publish-WebState {
    if (!$script:WebReady) { return }
    $selects = @{}
    foreach ($name in 'AgyAccount','ClaudeAccount','SavedAccounts','GoogleProfile') {
        $selects[$name] = @{ items = @($ui[$name].Items | ForEach-Object { [string]$_ }); selected = $ui[$name].SelectedItem }
    }
    $state = @{
        type = 'state'
        mode = $ui.AgyMode.SelectedIndex
        selects = $selects
        services = $ui.BridgeStatus.Text -replace '\s+\|\s+', ' | '
        result = $ui.Result.Text
        claudeLabel = [string]$ui.ApplyClaude.Content
        canSignIn = $ui.SignIn.IsEnabled
        canAdd = $ui.AddAccount.IsEnabled
        canCancel = $ui.CancelSignIn.IsEnabled
        clearName = $script:ClearNewName
        clearGoogleName = $script:ClearGoogleName
        quota = $script:QuotaState
    } | ConvertTo-Json -Compress -Depth 6
    if ($state -ne $script:WebState) {
        $script:WebView.CoreWebView2.PostWebMessageAsJson($state)
        $script:WebState = $state
    }
    $script:ClearNewName = $false
    $script:ClearGoogleName = $false
}

function Receive-DesktopMessage($EventArgs) {
    if ($EventArgs.Source -ne $script:WebSource -or $EventArgs.WebMessageAsJson.Length -gt 1024) { return }
    try { $message = $EventArgs.WebMessageAsJson | ConvertFrom-Json } catch { return }
    $action = [string]$message.action
    if ($action -eq 'ready') {
        $script:WebReady = $true
        $script:WebState = ''
    } elseif ($action -eq 'pickMode') {
        if (($message.mode -is [int] -or $message.mode -is [long]) -and $message.mode -in 0,1) { $ui.AgyMode.SelectedIndex = $message.mode }
    } elseif ($action -eq 'pickAccount') {
        if ($message.name -in 'AgyAccount','ClaudeAccount','SavedAccounts','GoogleProfile' -and
            $message.value -is [string] -and $ui[$message.name].Items.Contains($message.value)) {
            $ui[$message.name].SelectedItem = $message.value
            if ($message.name -eq 'AgyAccount') { Reset-GptQuota }
        }
    } elseif ($action -in 'RefreshStatus','ApplyAgy','AgyModels','ApplyClaude','OpenDesktop','DesktopGuide','SignIn','RefreshAccounts','AddAccount','CancelSignIn','AddGoogle') {
        if ($action -eq 'AddGoogle') {
            if ($message.name -isnot [string] -or !$message.name.Trim() -or $message.name.Length -gt 40) { return }
            $ui.NewGoogleName.Text = $message.name.Trim()
        }
        if ($action -eq 'AddAccount') {
            if ($message.name -isnot [string] -or $message.name -notmatch '\A[a-zA-Z0-9][a-zA-Z0-9-]{0,39}\z') { return }
            $ui.NewAccountName.Text = $message.name
        }
        $button = $ui[$action]
        if ($button.IsEnabled) { $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) }
        if ($action -eq 'AddAccount' -and !$ui.NewAccountName.Text) { $script:ClearNewName = $true }
        if ($action -eq 'AddGoogle' -and !$ui.NewGoogleName.Text) { $script:ClearGoogleName = $true }
    }
    Publish-WebState
}

function Initialize-WebSurface {
    $sdk = Join-Path $script:Root 'runtime\webview2'
    $coreDll = Join-Path $sdk 'Microsoft.Web.WebView2.Core.dll'
    $wpfDll = Join-Path $sdk 'Microsoft.Web.WebView2.Wpf.dll'
    if (!(Test-Path -LiteralPath $coreDll -PathType Leaf) -or !(Test-Path -LiteralPath $wpfDll -PathType Leaf)) {
        throw 'Для HTML-интерфейса запусти install.ps1, чтобы установить WebView2.'
    }
    Add-Type -Path $coreDll
    Add-Type -Path $wpfDll
    $script:WebView = New-Object Microsoft.Web.WebView2.Wpf.WebView2
    $properties = New-Object Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties
    $properties.UserDataFolder = Join-Path $script:Root 'runtime\webview-profile'
    $script:WebView.CreationProperties = $properties
    $window.Background = [Windows.Media.BrushConverter]::new().ConvertFromString('#101117')
    $window.Width = 930
    $window.Height = 650
    $script:FallbackContent = $window.Content
    $window.Content = $script:WebView
    $script:WebView.Add_CoreWebView2InitializationCompleted({
        param($sender, $eventArgs)
        if (!$eventArgs.IsSuccess) {
            $window.Content = $script:FallbackContent
            $ui.Result.Text = 'WebView2 не запустился: ' + $eventArgs.InitializationException.Message
            return
        }
        try {
            $core = $sender.CoreWebView2
            $core.Settings.AreDevToolsEnabled = $false
            $core.Settings.AreDefaultContextMenusEnabled = $false
            $core.Settings.IsStatusBarEnabled = $false
            $assets = Join-Path $script:Root 'app\desktop-ui'
            $core.SetVirtualHostNameToFolderMapping('switcher.local', $assets, 'Deny')
            $core.Add_NavigationStarting({ param($sender, $eventArgs) if ($eventArgs.Uri -ne $script:WebSource) { $eventArgs.Cancel = $true } })
            $core.Add_NewWindowRequested({ param($sender, $eventArgs) $eventArgs.Handled = $true })
            $core.Add_WebMessageReceived({ param($sender, $eventArgs) Invoke-WindowAction { Receive-DesktopMessage $eventArgs } })
            $core.Add_DownloadStarting({ param($sender, $eventArgs) $eventArgs.Cancel = $true })
            $core.Add_PermissionRequested({ param($sender, $eventArgs) $eventArgs.State = 'Deny' })
            $core.Navigate($script:WebSource)
        } catch {
            $window.Content = $script:FallbackContent
            $ui.Result.Text = $_.Exception.Message
        }
    })
    $window.Add_Loaded({
        Invoke-WindowAction { $null = $script:WebView.EnsureCoreWebView2Async($null) }
    })
}
