# Makes the ready-to-install download: Streamline.zip with a "Streamline" folder inside, which goes
# straight into World of Warcraft\_forever_\Interface\AddOns. Only files the game needs go in it.
#   powershell -ExecutionPolicy Bypass -File tools\make-zip.ps1 [-Out some\folder]
param([string]$Out = (Join-Path $PSScriptRoot '..'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$toc = Get-Content (Join-Path $root 'Streamline.toc')
$version = ($toc | Select-String '^## Version:\s*(\S+)').Matches[0].Groups[1].Value
$files = @('Streamline.toc') + @($toc | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^#' }) +
    @('Bindings.xml', 'Arrow.tga', 'README.md', 'LICENSE')

$zip = Join-Path (Resolve-Path $Out).Path 'Streamline.zip'
if (Test-Path $zip) { Remove-Item $zip }
$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
try {
    foreach ($file in $files) {
        # A forward slash, so it also unzips into a folder outside Windows.
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $root $file), "Streamline/$file")
    }
} finally { $archive.Dispose() }
"Streamline $version, $($files.Count) files: $zip"
