[CmdletBinding()]
param([switch]$ExportTemplates, [switch]$NoImport, [switch]$IfNeeded)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$engine = Join-Path $root '.engine'
$cache = Join-Path $root '.cache'
$null = New-Item -ItemType Directory -Force -Path $engine, $cache
$version = '4.8-stable'
$launcher = Join-Path $engine "Godot_v$($version)_win64_console.exe"
$baseUrl = "https://github.com/godotengine/godot-builds/releases/download/$version"

function Get-VerifiedGodotFile([string]$name,[string]$out,[string]$hash) {
    $file = Join-Path $cache $out
    if (-not (Test-Path -LiteralPath $file) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $hash) {
        & curl.exe -fLsS --retry 3 "$baseUrl/$name" -o "$file.part"
        if ($LASTEXITCODE -ne 0) { throw "Falha ao baixar $name." }
        if ((Get-FileHash -LiteralPath "$file.part" -Algorithm SHA256).Hash -ne $hash) {
            throw "SHA-256 divergente para $name."
        }
        Move-Item -LiteralPath "$file.part" -Destination $file -Force
    }
    return $file
}

if (-not ((Test-Path -LiteralPath $launcher) -and (Test-Path -LiteralPath ($launcher.Replace('_console.exe','.exe'))))) {
    $file = Get-VerifiedGodotFile "Godot_v$($version)_win64.exe.zip" 'editor.zip' 'a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001'
    Expand-Archive -LiteralPath $file -DestinationPath $engine -Force
}
$null = New-Item -ItemType File -Force -Path (Join-Path $engine '_sc_')
if ($ExportTemplates) {
    $target = Join-Path $engine 'editor_data/export_templates/4.8.stable'
    if (-not (Test-Path -LiteralPath (Join-Path $target 'windows_release_x86_64.exe'))) {
        $file = Get-VerifiedGodotFile "Godot_v$($version)_export_templates.tpz" 'templates.tpz' 'b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78'
        $null = New-Item -ItemType Directory -Force -Path $target
        & tar.exe -xf $file -C $target --strip-components 1 'templates/windows*' 'templates/version.txt'
        if ($LASTEXITCODE -ne 0) { throw 'Falha ao extrair os modelos Windows.' }
    }
}
$game = Join-Path $root 'game'
$stamp = Join-Path $cache "import-$version.ok"
if ($IfNeeded -and (Test-Path -LiteralPath $stamp) -and (Test-Path -LiteralPath (Join-Path $game '.godot/imported'))) {
    $last = (Get-Item -LiteralPath $stamp).LastWriteTimeUtc
    $newer = Get-ChildItem -LiteralPath $game -File -Recurse | Where-Object {
        $_.FullName -notlike '*\.godot\*' -and $_.LastWriteTimeUtc -gt $last
    } | Select-Object -First 1
    if ($null -eq $newer) { return }
}
& $launcher --version
if ($LASTEXITCODE -ne 0) { throw 'Falha ao executar o Godot.' }
if (-not $NoImport) {
    & $launcher --headless --path $game --import
    if ($LASTEXITCODE -ne 0) { throw 'Falha na importacao de recursos.' }
    [IO.File]::WriteAllText($stamp, $version)
}
