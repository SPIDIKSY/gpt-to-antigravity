function Get-CcgpNativePath {
    $direct = Get-Command ccgp.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($direct) { return $direct.Source }
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
    $package = "npm\node_modules\@cc-go-proxy\ccgp\node_modules\@cc-go-proxy\ccgp-w32-$arch\bin\ccgp.exe"
    $file = Join-Path $env:APPDATA $package
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw 'Исполняемый файл ccgp не найден.' }
    $file
}

function Invoke-CcgpCapture([string]$Arguments) {
    $start = [Diagnostics.ProcessStartInfo]::new((Get-CcgpNativePath), $Arguments)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(8000)) {
            $process.Kill()
            throw 'ccgp не ответил вовремя.'
        }
        if ($process.ExitCode -ne 0) { throw "Команда ccgp завершилась с кодом $($process.ExitCode)." }
        $stdout.GetAwaiter().GetResult()
    } finally { $process.Dispose() }
}

function Start-AccountLogin([string]$Provider) {
    if ($script:Login -and !$script:Login.Process.HasExited) { throw 'Уже идёт вход в аккаунт.' }
    if ($Provider -notmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,39}\z') { throw 'У подключения некорректное имя.' }
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = Get-CcgpNativePath
    $start.Arguments = "--login $Provider"
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    $process = [Diagnostics.Process]::Start($start)
    $process.StandardInput.Close()
    $script:Login = @{
        Process = $process
        Output = $process.StandardOutput.ReadLineAsync()
        Errors = $process.StandardError.ReadLineAsync()
        Browser = $false
    }
    Set-LoginControls $false
    $ui.Result.Text = 'Подготавливаю ссылку для входа в ChatGPT…'
}

function Open-LoginLink([string]$Line) {
    if ($script:Login.Browser) { return }
    foreach ($match in [regex]::Matches($Line, 'https://[^\s<>"'']+')) {
        $uri = $null
        if ([Uri]::TryCreate($match.Value, 'Absolute', [ref]$uri) -and $uri.Host -eq 'auth.openai.com' -and
            $uri.AbsolutePath -eq '/oauth/authorize' -and $uri.IsDefaultPort -and !$uri.UserInfo) {
            Start-Process $uri.AbsoluteUri
            $script:Login.Browser = $true
            $ui.Result.Text = 'Подтверди вход в браузере. Окно обновится после входа.'
            return
        }
    }
}

function Read-LoginOutput([string]$Key, $Reader) {
    $task = $script:Login[$Key]
    for ($i = 0; $task -and $task.IsCompleted -and $i -lt 12; $i++) {
        $line = $task.GetAwaiter().GetResult()
        if ($null -eq $line) { $task = $null; break }
        Open-LoginLink $line
        $task = $Reader.ReadLineAsync()
    }
    $script:Login[$Key] = $task
}

function Update-AccountLogin {
    if (!$script:Login) { return }
    $process = $script:Login.Process
    Read-LoginOutput Output $process.StandardOutput
    Read-LoginOutput Errors $process.StandardError
    if ($process.HasExited -and !$script:Login.Output -and !$script:Login.Errors) {
        $code = $process.ExitCode
        $process.Dispose()
        $script:Login = $null
        Set-LoginControls $true
        Update-AccountControls
        $ui.Result.Text = if ($code -eq 0) { 'Вход подтверждён. Аккаунт доступен в списке.' } else {
            "Вход не завершён (ccgp: код $code). Выбери подключение и повтори вход."
        }
    }
}

function Add-ChatGptAccount([string]$Name) {
    if ($Name -notmatch '\A[a-zA-Z0-9][a-zA-Z0-9-]{0,39}\z') {
        throw 'Используй до 40 латинских букв, цифр или дефисов. Начни с буквы или цифры.'
    }
    $created = $script:Accounts | Where-Object Name -eq $Name | Select-Object -First 1
    if ($created -and $created.Type -ne 'codex') { throw 'Это имя уже занято другим типом подключения.' }
    if (!$created) {
        $null = Invoke-CcgpCapture "--profile add $Name --like codex"
        Update-AccountControls
        $created = $script:Accounts | Where-Object Name -eq $Name | Select-Object -First 1
    }
    if (!$created -or !$created.Provider) { throw 'Подключение создано, но ccgp не вернул имя провайдера.' }
    $ui.SavedAccounts.SelectedItem = $created.Name
    Start-AccountLogin $created.Provider
}

function Set-DesktopConnection([string]$Profile) {
    if ($Profile -notmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]*\z') { throw 'Выбери подключение ccgp для Claude Desktop.' }
    $file = Join-Path $script:Root 'runtime\claude-desktop-route.json'
    $key = $null
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        $key = (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).key
    }
    if ($key -notmatch '\A[0-9a-f]{64}\z') {
        $bytes = New-Object byte[] 32
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
        $key = [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
    }
    $json = @{ profile = $Profile; key = $key } | ConvertTo-Json -Compress
    $pending = $file + '.tmp'
    [IO.File]::WriteAllText($pending, $json, [Text.UTF8Encoding]::new($false))
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        [IO.File]::Replace($pending, $file, [System.Management.Automation.Language.NullString]::Value)
    } else {
        [IO.File]::Move($pending, $file)
    }
    $key
}

function Close-AccountLogin {
    if (!$script:Login) { return }
    if (!$script:Login.Process.HasExited) { $script:Login.Process.Kill() }
    $script:Login.Process.Dispose()
    $script:Login = $null
}
