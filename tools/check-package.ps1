[CmdletBinding()]
param([switch]$Headless)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$archive = Join-Path $root 'build/SerraDoVento-Windows-x64.zip'
$dest = Join-Path $root ('build/QA/' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -Path $dest -ItemType Directory
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash
$checksum = (Get-Content -LiteralPath "$archive.sha256" -Raw).Split(' ')[0]
if ($checksum -ne $hash) { throw 'Checksum do arquivo ZIP incorreto.' }
Expand-Archive -LiteralPath $archive -DestinationPath $dest
$files = @('SerraDoVento.exe','SerraDoVento.pck','LICENSE','NOTICE.txt','GODOT-COPYRIGHT.txt',
    'GODOT-LICENSE.txt','OFL.txt','LEIA-ME.txt','modelos/planador.glb','modelos/painel-integro.obj',
    'modelos/painel-perfurado.obj')
$contents = @(Get-ChildItem -LiteralPath $dest -Recurse -File | ForEach-Object {
    $_.FullName.Substring($dest.Length+1).Replace('\','/')
})
$diff = Compare-Object -ReferenceObject $files -DifferenceObject $contents
if ($diff) { throw "Arquivos inesperados no pacote $diff." }
foreach ($item in $files) {
    $source = (Get-FileHash -LiteralPath (Join-Path $root "build/windows/$item")).Hash
    $copy = (Get-FileHash -LiteralPath (Join-Path $dest $item)).Hash
    if ($source -ne $copy) { throw "Divergencia no arquivo $item." }
}
$binary = Join-Path $dest 'SerraDoVento.exe'
$metadata = (Get-Item -LiteralPath $binary).VersionInfo
if ($metadata.ProductName -ne 'Serra do Vento') { throw 'Faltam metadados do executavel.' }
$log = Join-Path $dest 'check.log'
$argsForGame = @('--windowed','--position','12000,12000','--resolution','1280x720','--audio-driver','Dummy',
    '--quit-after','8500','--log-file',('"{0}"' -f $log))
if ($Headless) { $argsForGame += @('--headless','--max-fps','120') }
# As geometrias do teste usam nomes diferentes do exemplo do ZIP.
$fixtures = Join-Path $dest 'modelos'
$null = New-Item -Path $fixtures -ItemType Directory -Force
Copy-Item -LiteralPath (Join-Path $root 'game/art/plane/visitante.glb') -Destination $fixtures
@'
v -1 -0.5 0
v 1 -0.5 0
v 1 0.5 0
v -1 0.5 0
f 1 2 3 4
'@ | Set-Content -LiteralPath (Join-Path $fixtures 'placa.obj') -Encoding Ascii
@'
solid placa
facet normal 0 -1 0
  outer loop
    vertex -1000 0 -500
    vertex 1000 0 -500
    vertex 1000 0 500
  endloop
endfacet
facet normal 0 -1 0
  outer loop
    vertex -1000 0 -500
    vertex 1000 0 500
    vertex -1000 0 500
  endloop
endfacet
endsolid placa
'@ | Set-Content -LiteralPath (Join-Path $fixtures 'placa.stl') -Encoding Ascii
$argsForGame += @('--','--test','--smoke','--smoke-models')
$run = Start-Process -FilePath $binary -WorkingDirectory $dest -WindowStyle Hidden -PassThru -ArgumentList $argsForGame
$null = $run.Handle
if (!$run.WaitForExit(120000)) {
    $run.Kill()
    throw 'O jogo nao encerrou o ensaio a tempo.'
}
$run.WaitForExit()
$content = [IO.File]::ReadAllText($log)
if ($run.ExitCode -ne 0 -or $content -match '(?m)^(SCRIPT ERROR:|ERROR:|WARNING:)' -or
    $content -notmatch 'FLIGHT_READY' -or $content -notmatch 'EXAMPLE_READY' -or $content -notmatch 'TUNNEL_READY' -or
    $content -notmatch 'MODELS_READY' -or $content -notmatch 'SAMPLE_READY' -or $content -notmatch 'SEQUENCE_READY' -or
    $content -notmatch 'PILOT_READY' -or $content -notmatch 'STUDIES_READY' -or $content -notmatch 'VOLUME_READY' -or
    $content -notmatch 'JET_READY' -or $content -notmatch 'FORCES_READY' -or
    $content -notmatch 'CONDITIONS_READY' -or $content -notmatch 'THERMAL_READY' -or
    $content -notmatch 'GLIDER_READY' -or $content -notmatch 'SECTION_READY') {
    Get-Content -LiteralPath $log -Tail 30
    throw "Falha no jogo descompactado. Consulte $log"
}
Write-Host ("OK   {0} {1}, {2} arquivos. SHA256 {3}" -f $metadata.ProductName, $metadata.ProductVersion, $files.Count, $hash)
Write-Host $content
# Only the exact files just verified in this fresh test directory are temporary.
foreach ($item in $files) {
    Remove-Item -LiteralPath (Join-Path $dest $item) -Force
}
foreach ($item in @('visitante.glb','placa.obj','placa.stl')) {
    Remove-Item -LiteralPath (Join-Path $fixtures $item) -Force
}
Write-Host "Log $log"
