$script:QuotaQuery = $null
$script:QuotaState = @{ state = 'idle' }
$script:QuotaProvider = ''
$script:QuotaRetryAt = [DateTime]::MinValue

function Update-GptQuota {
    if ($script:QuotaQuery -and $script:QuotaQuery.Process.HasExited) {
        $request = $script:QuotaQuery
        $script:QuotaQuery = $null
        try {
            $data = $request.Output.GetAwaiter().GetResult() | ConvertFrom-Json
            if ($request.Provider -eq $script:QuotaProvider) { $script:QuotaState = $data }
        } catch { $script:QuotaState = @{ state = 'unavailable' } }
        finally { $request.Process.Dispose() }
    }
    if ($ui.AgyMode.SelectedIndex -ne 1 -or !$window.IsVisible) { return }
    $name = $ui.AgyAccount.SelectedItem
    $account = $script:Accounts | Where-Object Name -eq $name | Select-Object -First 1
    $provider = [string]$account.Provider
    if ($provider -ne $script:QuotaProvider) {
        $script:QuotaProvider = $provider
        $script:QuotaRetryAt = [DateTime]::MinValue
    }
    if (!$provider) {
        $script:QuotaState = @{ state = 'signIn' }
        return
    }
    if ($script:QuotaQuery -or [DateTime]::UtcNow -lt $script:QuotaRetryAt) { return }
    $script:QuotaRetryAt = [DateTime]::UtcNow.AddSeconds(90)
    $script:QuotaState = @{ state = 'loading' }
    try {
        $node = Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
        $helper = Join-Path $PSScriptRoot 'codex-quota.cjs'
        $safeProfile = if ($name -match '\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,39}\z') { " $name" } else { '' }
        $start = [Diagnostics.ProcessStartInfo]::new($node.Source, ('"' + $helper + '" ' + $provider + $safeProfile))
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $process = [Diagnostics.Process]::Start($start)
        $script:QuotaQuery = @{ Process = $process; Output = $process.StandardOutput.ReadToEndAsync(); Provider = $provider }
    } catch { $script:QuotaState = @{ state = 'unavailable' } }
}

function Reset-GptQuota {
    $script:QuotaProvider = ''
    $script:QuotaState = @{ state = 'loading' }
    $script:QuotaRetryAt = [DateTime]::MinValue
}
