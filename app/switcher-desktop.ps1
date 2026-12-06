function Get-DesktopGatewayFile([string]$ConfigRoot) {
    $metadata = Join-Path $ConfigRoot 'configLibrary\_meta.json'
    if (!(Test-Path -LiteralPath $metadata -PathType Leaf)) { return }
    $applied = (Get-Content -LiteralPath $metadata -Raw -Encoding UTF8 | ConvertFrom-Json).appliedId
    $parsed = [Guid]::Empty
    if (![Guid]::TryParse([string]$applied, [ref]$parsed)) { return }
    $file = Join-Path $ConfigRoot "configLibrary\$applied.json"
    if (Test-Path -LiteralPath $file -PathType Leaf) { $file }
}

function Update-DesktopGateway([string]$ConfigRoot, [string]$Key, [int]$Port) {
    $file = Get-DesktopGatewayFile $ConfigRoot
    if (!$file) { return $false }
    $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
    $oldEndpoint = [string]$data.inferenceGatewayBaseUrl
    if ($data.inferenceProvider -ne 'gateway' -or
        $oldEndpoint -notin 'http://127.0.0.1:18765', 'http://localhost:18765', "http://127.0.0.1:$Port", "http://localhost:$Port") {
        return $false
    }
    $newEndpoint = "http://127.0.0.1:$Port"
    if ($oldEndpoint -eq $newEndpoint -and $data.inferenceGatewayApiKey -eq $Key) { return $true }
    $data | Add-Member -NotePropertyName inferenceGatewayBaseUrl -NotePropertyValue $newEndpoint -Force
    $data | Add-Member -NotePropertyName inferenceGatewayApiKey -NotePropertyValue $Key -Force
    $data | Add-Member -NotePropertyName inferenceCredentialKind -NotePropertyValue 'static' -Force
    $pending = $file + '.switcher.tmp'
    [IO.File]::WriteAllText($pending, ($data | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
    [IO.File]::Replace($pending, $file, [System.Management.Automation.Language.NullString]::Value)
    $true
}

function Get-ClaudeDesktopProcesses {
    $locations = @(Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue | ForEach-Object InstallLocation)
    if (!$locations.Count) {
        $locations = @(Get-AppxPackage | Where-Object PackageFamilyName -Like 'Claude_*' | ForEach-Object InstallLocation)
    }
    foreach ($process in Get-Process -Name Claude -ErrorAction SilentlyContinue) {
        $exe = $process.Path
        if (!$exe) { continue }
        foreach ($location in $locations) {
            if ($exe.StartsWith($location.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
                $process
                break
            }
        }
    }
}

function Close-ClaudeDesktop {
    $running = @(Get-ClaudeDesktopProcesses)
    if (!$running.Count) { return $true }
    $answer = [Windows.MessageBox]::Show($window, 'Claude Desktop будет закрыт. Продолжить?', 'Перезапуск Claude Desktop', 'YesNo', 'Question')
    if ($answer -ne 'Yes') { return $false }
    foreach ($process in $running) {
        if (!$process.HasExited -and $process.MainWindowHandle -ne 0) { $null = $process.CloseMainWindow() }
    }
    $until = [DateTime]::UtcNow.AddSeconds(3)
    do {
        $remaining = @($running | Where-Object { !$_.HasExited })
        if (!$remaining.Count) { return $true }
        Start-Sleep -Milliseconds 150
    } while ([DateTime]::UtcNow -lt $until)
    $force = [Windows.MessageBox]::Show($window, 'Окно свернулось в трей. Полностью закрыть Claude Desktop?', 'Claude Desktop', 'YesNo', 'Question')
    if ($force -ne 'Yes') { return $false }
    foreach ($process in $remaining) {
        if (!$process.HasExited) { $process.Kill(); $null = $process.WaitForExit(3000) }
    }
    if ($remaining | Where-Object { !$_.HasExited }) { throw 'Claude Desktop не завершился. Закрой его из трея и повтори.' }
    $true
}

function Restart-ClaudeDesktop {
    $file = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\claude-desktop.exe'
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw 'Claude Desktop не найден.' }
    $selected = if ($ui.ClaudeAccount.SelectedIndex -gt 0) { [string]$ui.ClaudeAccount.SelectedItem } else { '' }
    $port = [int]$script:Ports.claude
    $cfg = Join-Path $env:LOCALAPPDATA 'Claude-3p'
    if ($selected -and !(Test-LocalPort $port)) {
        Start-BridgeLauncher
        throw 'Мост Claude запускается. Повтори после появления статуса «работает».'
    }
    if (!(Close-ClaudeDesktop)) { return }
    if ($selected) {
        $key = Set-DesktopConnection $selected
        if (!(Update-DesktopGateway $cfg $key $port)) {
            Start-Process -FilePath $file
            Show-DesktopSetup $key $port
            return
        }
    }
    Start-Process -FilePath $file
    $ui.Result.Text = if ($selected) { "Claude Desktop перезапущен · $selected" } else { 'Claude Desktop перезапущен с текущим подключением.' }
}

function Show-DesktopSetup([string]$Key, [int]$Port) {
    $url = "http://127.0.0.1:$Port"
    $text = "В Claude Desktop открой Developer → Configure Third-Party Inference → Gateway. Адрес: $url. " +
        'Выбери Static API key и Bearer. Скопировать ключ локального моста?'
    $answer = [Windows.MessageBox]::Show($window, $text, 'Подключение Claude Desktop', 'YesNo', 'Information')
    if ($answer -eq 'Yes') { [Windows.Clipboard]::SetText($Key) }
}
