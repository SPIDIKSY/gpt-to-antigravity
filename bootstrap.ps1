param(
  [string]$Repo = $(if ($env:SWITCHER_REPO) { $env:SWITCHER_REPO } else { 'SPIDIKSY/gpt-to-antigravity' }),
  [string]$Branch = $(if ($env:SWITCHER_BRANCH) { $env:SWITCHER_BRANCH } else { 'main' }),
  [string]$Tag = $(if ($env:SWITCHER_TAG) { $env:SWITCHER_TAG } else { '' }),
  [string]$InstallDir = $(if ($env:SWITCHER_DIR) { $env:SWITCHER_DIR } else { Join-Path $env:LOCALAPPDATA 'GPT-to-Antigravity' }),
  [string]$ArchivePath,
  [string]$CommitSha,
  [switch]$NoLaunch
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

$skipLaunch = $NoLaunch -or ($env:SWITCHER_NO_LAUNCH -eq '1')
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('gpt-to-antigravity-' + [Guid]::NewGuid().ToString('N'))
$downloadedArchive = $null
$resolvedSha = $CommitSha
$installedVersion = ''

try {
  $null = New-Item -ItemType Directory -Force -Path $tempRoot
  $zipFile = $ArchivePath
  if (-not $zipFile) {
    if ($Repo -notmatch '\A[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z') {
      throw "Invalid repository format: $Repo"
    }

    $selectedTag = $Tag
    if (-not $selectedTag -and -not $env:SWITCHER_BRANCH) {
      try {
        $release = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$Repo/releases/latest" `
          -Headers @{ 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8
        if ($release.tag_name -and $release.tag_name -match '\A[A-Za-z0-9._-]+\z') {
          $selectedTag = [string]$release.tag_name
        }
      } catch {
        Write-Verbose "No latest release found, falling back to branch $Branch."
      }
    }

    $downloadedArchive = Join-Path $tempRoot 'source.zip'
    if ($selectedTag) {
      $uri = "https://github.com/$Repo/archive/refs/tags/$selectedTag.zip"
      $installedVersion = $selectedTag
    } else {
      if (-not $resolvedSha) {
        try {
          $sha = (Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$Repo/commits/$Branch" `
            -Headers @{ Accept = 'application/vnd.github.sha'; 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8).Trim()
          if ($sha -match '\A[0-9a-f]{40}\z') { $resolvedSha = $sha }
        } catch {
          Write-Warning "Could not fetch commit SHA: $($_.Exception.Message)"
        }
      }
      $uri = "https://github.com/$Repo/archive/refs/heads/$Branch.zip"
      $installedVersion = $resolvedSha
    }

    Write-Output "Downloading $uri..."
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $downloadedArchive
    $zipFile = $downloadedArchive
  }

  $extractDir = Join-Path $tempRoot 'extracted'
  [IO.Compression.ZipFile]::ExtractToDirectory($zipFile, $extractDir)

  $subDirs = @(Get-ChildItem -LiteralPath $extractDir -Directory)
  $files = @(Get-ChildItem -LiteralPath $extractDir -File)
  $sourceRoot = if ($subDirs.Count -eq 1 -and $files.Count -eq 0) { $subDirs[0].FullName } else { $extractDir }

  if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'install.ps1') -PathType Leaf)) {
    throw 'Archive does not contain install.ps1.'
  }

  $null = New-Item -ItemType Directory -Force -Path $InstallDir
  $existingProfiles = Test-Path -LiteralPath (Join-Path $InstallDir 'app\profiles.json') -PathType Leaf
  $legacyWeb = Join-Path $InstallDir 'app\web'
  if (Test-Path -LiteralPath $legacyWeb -PathType Container) {
    Remove-Item -LiteralPath $legacyWeb -Recurse -Force -ErrorAction SilentlyContinue
  }

  Get-ChildItem -LiteralPath $sourceRoot -Force | ForEach-Object {
    if ($_.Name -eq 'runtime') { return }
    $dest = Join-Path $InstallDir $_.Name
    if ($_.PSIsContainer) {
      Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Force | ForEach-Object {
        $rel = $_.FullName.Substring($sourceRoot.Length).TrimStart('\', '/')
        if ($existingProfiles -and ($rel -ieq 'app\profiles.json' -or $rel -ieq 'app/profiles.json')) { return }
        $targetFile = Join-Path $InstallDir $rel
        $targetParent = Split-Path -Parent $targetFile
        if (-not (Test-Path -LiteralPath $targetParent -PathType Container)) {
          $null = New-Item -ItemType Directory -Force -Path $targetParent
        }
        Copy-Item -LiteralPath $_.FullName -Destination $targetFile -Force
      }
    } else {
      Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
    }
  }

  if ($installedVersion -or $resolvedSha) {
    $runtimeDir = Join-Path $InstallDir 'runtime'
    $null = New-Item -ItemType Directory -Force -Path $runtimeDir
    if ($installedVersion) {
      [IO.File]::WriteAllText((Join-Path $runtimeDir 'installed-version.txt'), $installedVersion, [Text.UTF8Encoding]::new($false))
    }
    if ($resolvedSha -match '\A[0-9a-f]{40}\z') {
      [IO.File]::WriteAllText((Join-Path $runtimeDir 'installed-commit.txt'), $resolvedSha, [Text.UTF8Encoding]::new($false))
    }
  }

  & (Join-Path $InstallDir 'install.ps1') -NoLaunch:$skipLaunch
} finally {
  if ($downloadedArchive -and (Test-Path -LiteralPath $downloadedArchive -PathType Leaf)) {
    Remove-Item -LiteralPath $downloadedArchive -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path -LiteralPath $tempRoot -PathType Container) {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
  }
}
