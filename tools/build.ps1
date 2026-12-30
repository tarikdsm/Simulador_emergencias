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
$models = Join-Path $dest 'modelos'
$null = New-Item -ItemType Directory -Force -Path $models
$glider = Join-Path $models 'planador.glb'
Copy-Item -LiteralPath (Join-Path $root 'game/art/plane/planador.glb') -Destination $glider -Force
$panels = @('painel-integro.obj','painel-perfurado.obj')
foreach ($panel in $panels) {
    Copy-Item -LiteralPath (Join-Path $root "game/art/plane/ensaios/$panel") -Destination $models -Force
}
if ($Zip) {
    $zipPath = Join-Path $root 'build/SerraDoVento-Windows-x64.zip'
    $files = @('SerraDoVento.exe','SerraDoVento.pck','LICENSE','NOTICE.txt','GODOT-COPYRIGHT.txt',
        'GODOT-LICENSE.txt','OFL.txt','LEIA-ME.txt') | ForEach-Object { Join-Path $dest $_ }
    Compress-Archive -LiteralPath $files -DestinationPath $zipPath -Force
    # Include only the three project examples. Player files stay local.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Update)
    try {
        $null = [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $glider, 'modelos/planador.glb')
        foreach ($panel in $panels) {
            $null = [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $models $panel), "modelos/$panel")
        }
    } finally { $archive.Dispose() }
    $sha = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    "$sha  SerraDoVento-Windows-x64.zip" | Set-Content -LiteralPath "$zipPath.sha256" -Encoding Ascii
    Write-Host "$sha  $zipPath"
}
