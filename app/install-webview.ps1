$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$target = Join-Path $root 'runtime\webview2'
$arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
$version = '1.0.4370.26'
$entries = @(
    'lib/net462/Microsoft.Web.WebView2.Core.dll',
    'lib/net462/Microsoft.Web.WebView2.Wpf.dll',
    "runtimes/win-$arch/native/WebView2Loader.dll"
)
$missing = $entries | Where-Object { !(Test-Path -LiteralPath (Join-Path $target ($_ -split '/')[-1]) -PathType Leaf) }
if (!$missing) { return }

Add-Type -AssemblyName System.IO.Compression.FileSystem
$package = [IO.Path]::GetTempFileName()
try {
    $uri = "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$version/microsoft.web.webview2.$version.nupkg"
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $package
    $zip = [IO.Compression.ZipFile]::OpenRead($package)
    try {
        $null = New-Item -ItemType Directory -Force -Path $target
        foreach ($name in $entries) {
            $entry = $zip.GetEntry($name)
            if (!$entry) { throw "В пакете WebView2 отсутствует $name." }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $target $entry.Name), $true)
        }
    } finally { $zip.Dispose() }
} finally { Remove-Item -LiteralPath $package }
