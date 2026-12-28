[CmdletBinding()]
param([switch]$Zip)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
& (Join-Path $PSScriptRoot 'setup.ps1') -ExportTemplates
$dest = Join-Path $root 'build/windows'
$null = New-Item -ItemType Directory -Force -Path $dest
$engine = Join-Path $root '.engine/Godot_v4.8-stable_win64_console.exe'
& $engine --headless --path (Join-Path $root 'game') --export-release 'Windows' (Join-Path $dest 'SerraDoVento.exe')
if ($LASTEXITCODE -ne 0) { throw "Falha ao exportar para $dest." }
foreach ($asset in @('LICENSE','game/art/NOTICE.txt','game/art/GODOT-COPYRIGHT.txt','game/art/GODOT-LICENSE.txt','game/art/fonts/OFL.txt','docs/LEIA-ME.txt')) {
    Copy-Item -LiteralPath (Join-Path $root $asset) -Destination $dest -Force
}
if ($Zip) {
    $zipPath = Join-Path $root 'build/SerraDoVento-Windows-x64.zip'
    $files = @('SerraDoVento.exe','SerraDoVento.pck','LICENSE','NOTICE.txt','GODOT-COPYRIGHT.txt',
        'GODOT-LICENSE.txt','OFL.txt','LEIA-ME.txt') | ForEach-Object { Join-Path $dest $_ }
    Compress-Archive -LiteralPath $files -DestinationPath $zipPath -Force
    $sha = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    "$sha  SerraDoVento-Windows-x64.zip" | Set-Content -LiteralPath "$zipPath.sha256" -Encoding Ascii
    Write-Host "$sha  $zipPath"
}
