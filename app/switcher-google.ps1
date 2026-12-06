function Get-GoogleProfiles {
    $first = Get-PreferredAntigravityProfile
    $first | Select-Object id,@{Name='name';Expression={'Основной · русский'}},userDataDir,executable
    $file = Join-Path $script:Root 'runtime\google-profiles.json'
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { return }
    $stored = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($record in $stored) {
        if ($record.id -notmatch '\A[0-9a-f]{32}\z' -or !$record.name) { continue }
        [pscustomobject]@{
            id = $record.id
            name = $record.name
            userDataDir = Join-Path $script:Root "runtime\antigravity-accounts\$($record.id)"
            executable = $first.executable
        }
    }
}

function Update-GoogleProfiles {
    $script:GoogleProfiles = @(Get-GoogleProfiles)
    Set-Choices $ui.GoogleProfile @($script:GoogleProfiles | ForEach-Object Name)
}

function Add-GoogleProfile([string]$Name) {
    if (!$Name -or $Name.Length -gt 40 -or $Name -match '[\x00-\x1f]') { throw 'Введи название аккаунта длиной до 40 символов.' }
    if ($script:GoogleProfiles | Where-Object Name -eq $Name) { throw 'Аккаунт с таким названием уже есть.' }
    $file = Join-Path $script:Root 'runtime\google-profiles.json'
    $rows = if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json }
    $next = @($rows | Where-Object { $_ }) + @(@{ id = [Guid]::NewGuid().ToString('N'); name = $Name })
    [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $next -Depth 4), [Text.UTF8Encoding]::new($false))
    Update-GoogleProfiles
    $ui.GoogleProfile.SelectedItem = $Name
    $ui.NewGoogleName.Clear()
    $ui.Result.Text = 'Профиль добавлен. Выбери его в Antigravity и войди в Google в открывшемся окне.'
}
