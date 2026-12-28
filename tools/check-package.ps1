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
    'GODOT-LICENSE.txt','OFL.txt','LEIA-ME.txt')
$diff = Compare-Object -ReferenceObject $files -DifferenceObject @(Get-ChildItem -LiteralPath $dest -Name)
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
    '--quit-after','1200','--log-file',('"{0}"' -f $log))
if ($Headless) { $argsForGame += '--headless' }
$argsForGame += @('--','--test','--smoke')
$run = Start-Process -FilePath $binary -WorkingDirectory $dest -WindowStyle Hidden -PassThru -ArgumentList $argsForGame
$null = $run.Handle
if (!$run.WaitForExit(120000)) {
    $run.Kill()
    throw 'O jogo nao encerrou o ensaio a tempo.'
}
$run.WaitForExit()
$content = [IO.File]::ReadAllText($log)
if ($run.ExitCode -ne 0 -or $content -match '(?m)^(SCRIPT ERROR:|ERROR:|WARNING:)' -or
    $content -notmatch 'FLIGHT_READY' -or $content -notmatch 'EXAMPLE_READY') {
    Get-Content -LiteralPath $log -Tail 30
    throw "Falha no jogo descompactado. Consulte $log"
}
Write-Host ("OK   {0} {1}, {2} arquivos. SHA256 {3}" -f $metadata.ProductName, $metadata.ProductVersion, $files.Count, $hash)
Write-Host $content
# Only the exact files just verified in this fresh test directory are temporary.
foreach ($item in $files) {
    Remove-Item -LiteralPath (Join-Path $dest $item) -Force
}
Write-Host "Log $log"
