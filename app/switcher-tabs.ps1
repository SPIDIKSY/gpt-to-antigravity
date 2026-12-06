function Set-Choices($Box, [string[]]$Names) {
    $chosen = $Box.SelectedItem
    $Box.Items.Clear()
    foreach ($name in $Names) { $null = $Box.Items.Add($name) }
    if ($Box.Items.Count) {
        $index = if ($null -ne $chosen) { $Box.Items.IndexOf($chosen) } else { -1 }
        $Box.SelectedIndex = [Math]::Max(0, $index)
    }
}

function Set-LoginControls([bool]$Enabled) {
    $ui.AddAccount.IsEnabled = $Enabled
    $ui.CancelSignIn.IsEnabled = !$Enabled
    $ui.SignIn.IsEnabled = $Enabled -and $ui.SavedAccounts.Items.Count -gt 0
}

function Update-AccountControls {
    try {
        $script:Accounts = @(Get-CcgpProfiles)
        $script:AccountsLoaded = $true
    } catch { $ui.Result.Text = $_.Exception.Message; return }
    $gpt = @($script:Accounts | Where-Object Type -eq 'codex' | ForEach-Object Name)
    Set-Choices $ui.AgyAccount $gpt
    Set-Choices $ui.SavedAccounts $gpt
    Set-Choices $ui.ClaudeAccount (@('Claude Desktop — текущее подключение') + @($script:Accounts | ForEach-Object Name))
    Set-LoginControls (!$script:Login)
}

function Initialize-SwitcherControls {
    $ui.AgyMode.Add_SelectionChanged({
        $ui.AgyAccountRow.Visibility = if ($ui.AgyMode.SelectedIndex -eq 1) { 'Visible' } else { 'Collapsed' }
    })
    $ui.AgyMode.SelectedIndex = 0
    Set-Choices $ui.ClaudeAccount @('Claude Desktop — текущее подключение')
    Update-GoogleProfiles
    Set-LoginControls $true

    $ui.RefreshStatus.Add_Click({ Invoke-WindowAction {
        Start-BridgeLauncher
        Reset-GptQuota
        Update-Status
    } })
    $ui.ApplyAgy.Add_Click({ Invoke-WindowAction {
        $account = ''
        if ($ui.AgyMode.SelectedIndex -eq 1) {
            $account = [string]$ui.AgyAccount.SelectedItem
            if (!$account) { throw 'Добавь аккаунт ChatGPT во вкладке «Аккаунты».' }
        }
        $install = Start-AntigravityProfile $script:GoogleProfiles[$ui.GoogleProfile.SelectedIndex] $account
        $mode = if ($account) { "GPT · $account" } else { 'Gemini' }
        $ui.Result.Text = "Antigravity $($install.Version) запущен · $mode"
    } })
    $ui.AgyModels.Add_Click({ Invoke-WindowAction {
        $models = @(Get-BridgeModels) -join [Environment]::NewLine
        $null = [Windows.MessageBox]::Show($window, $models, 'Модели моста GPT')
    } })
    $ui.ApplyClaude.Add_Click({ Invoke-WindowAction { Restart-ClaudeDesktop } })
    $ui.OpenDesktop.Add_Click({ Invoke-WindowAction {
        $file = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\claude-desktop.exe'
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw 'Claude Desktop не найден.' }
        Start-Process -FilePath $file
    } })
    $ui.DesktopGuide.Add_Click({ Invoke-WindowAction {
        if ($ui.ClaudeAccount.SelectedIndex -lt 1) { throw 'Выбери подключение ccgp для Claude Desktop.' }
        $key = Set-DesktopConnection ([string]$ui.ClaudeAccount.SelectedItem)
        Show-DesktopSetup $key ([int]$script:Ports.claude)
    } })
    $ui.AddGoogle.Add_Click({ Invoke-WindowAction { Add-GoogleProfile $ui.NewGoogleName.Text.Trim() } })
    $ui.RefreshAccounts.Add_Click({ Invoke-WindowAction { Update-AccountControls } })
    $ui.SignIn.Add_Click({ Invoke-WindowAction {
        $name = $ui.SavedAccounts.SelectedItem
        $account = $script:Accounts | Where-Object Name -eq $name | Select-Object -First 1
        if (!$account) { throw 'Выбери аккаунт ChatGPT.' }
        Start-AccountLogin $account.Provider
    } })
    $ui.CancelSignIn.Add_Click({ Invoke-WindowAction {
        Close-AccountLogin
        Update-AccountControls
        $ui.Result.Text = 'Вход отменён.'
    } })
    $ui.AddAccount.Add_Click({ Invoke-WindowAction {
        Add-ChatGptAccount $ui.NewAccountName.Text.Trim()
        $ui.NewAccountName.Clear()
    } })
}
