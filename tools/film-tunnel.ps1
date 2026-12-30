# SPDX-License-Identifier: GPL-3.0-only
# Importe o projeto com tools/setup.ps1. Apenas a gravação requer ffmpeg.
[CmdletBinding(DefaultParameterSetName='Film')]
param(
    [ValidateSet('1280x720','1600x900','1920x1080')][string]$Resolution = '1600x900',
    [Parameter(ParameterSetName='Film')][switch]$Pilot,
    [Parameter(ParameterSetName='Check')][switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$binary = (Resolve-Path -LiteralPath (Join-Path $root '.engine/Godot_v4.8-stable_win64_console.exe')).Path
if (!$CheckOnly) { $ffmpeg = (Get-Command ffmpeg -CommandType Application).Source }
$topic = if ($Pilot) { 'Piloto' } else { 'Tunel' }
$script = if ($Pilot) { 'occupant_show' } else { 'tunnel_show' }
$tag = if ($Pilot) { 'PILOT_FILM' } elseif ($CheckOnly) { 'FILM_CHECK' } else { 'FILM' }
$video = "SerraDoVento-$topic.mp4"
$take = '{0}-{1}-{2}' -f $topic.ToLowerInvariant(),(Get-Date -Format 'yyyyMMdd-HHmmss'),$PID
$folder = New-Item -ItemType Directory -Path (Join-Path $root ".cache/$take") -Force
if (!$CheckOnly) { $build = New-Item -ItemType Directory -Path (Join-Path $root 'build') -Force }
$out = Join-Path $folder.FullName 'run.log'
$err = Join-Path $folder.FullName 'run.err'
$flags = @('--path','game','--audio-driver','Dummy','--fixed-fps','30','--disable-vsync')
if ($CheckOnly) {
    $flags += '--headless'
    Write-Host "Verificando o roteiro em $($folder.FullName)"
} else {
    $flags += @('--position','12000,12000','--resolution',$Resolution,'--windowed')
    Write-Host "Captura em $($folder.FullName)"
}
$flags += @('--script',"res://tests/$script.gd",'--','--test',"--out=res://../.cache/$take")
$game = Start-Process -FilePath $binary -ArgumentList $flags -WorkingDirectory $root -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput $out -RedirectStandardError $err
$null = $game.Handle
if (!$game.WaitForExit(900000)) {
    $game.Kill()
    throw "Tempo esgotado. Veja $out"
}
$game.WaitForExit()
$log = [IO.File]::ReadAllText($out) + [Environment]::NewLine + [IO.File]::ReadAllText($err)
if ($game.ExitCode -ne 0 -or $log -match '(?m)^(SCRIPT ERROR:|ERROR:|FAIL )' -or
    $log -notmatch "(?m)^$tag frames=(\d+) fps=30 ok=true") {
    throw "Falha na captura. Veja $out e $err"
}
$frames = [int]$Matches[1]
# One chapter per named take. Frame indices come from the same run that
# wrote the images, so the labels track any change to the walkthrough.
$takes = [regex]::Matches($log,'(?m)^TAKE ([0-9]+) ([^\r\n]+)')
if ($takes.Count -eq 0 -or [int]$takes[0].Groups[1].Value -ne 0) { throw 'Falta o primeiro capitulo.' }
$meta = [Collections.Generic.List[string]]::new()
$meta.Add(';FFMETADATA1')
$meta.Add("title=Serra do Vento - $topic")
for ($i = 0; $i -lt $takes.Count; $i++) {
    $first = [int]$takes[$i].Groups[1].Value
    $last = if ($i + 1 -lt $takes.Count) { [int]$takes[$i+1].Groups[1].Value } else { $frames }
    if ($first -ge $last) { throw 'Ordem de capitulos invalida.' }
    $label = ($takes[$i].Groups[2].Value -replace ' t=[-+.0-9]+$','').Trim()
    $label = $label.Replace('\','\\').Replace('=','\=').Replace(';','\;').Replace('#','\#')
    $meta.Add('[CHAPTER]')
    $meta.Add('TIMEBASE=1/30')
    $meta.Add("START=$first")
    $meta.Add("END=$last")
    $meta.Add("title=$label")
}
$chapters = Join-Path $folder.FullName 'chapters.ffmeta'
[IO.File]::WriteAllLines($chapters,$meta,[Text.UTF8Encoding]::new($false))
if ($CheckOnly) {
    Write-Host "$frames quadros verificados sem gravar imagens"
    return
}
$clip = Join-Path $folder.FullName $video
$images = Join-Path $folder.FullName '%05d.jpg'
& $ffmpeg -v error -framerate 30 -i $images -f ffmetadata -i $chapters -map 0:v -map_metadata 1 -map_chapters 1 -frames:v $frames -vf 'scale=in_range=pc:out_range=tv' `
    -c:v libx264 -pix_fmt yuv420p -crf 16 -preset fast -movflags +faststart -an $clip
if ($LASTEXITCODE) { throw 'Falha na codificacao do MP4.' }
& $ffmpeg -v error -xerror -i $clip -f null -
if ($LASTEXITCODE) { throw 'Falha na leitura do MP4.' }
Copy-Item -LiteralPath $clip -Destination $build.FullName -Force
Write-Host "$frames quadros em $($build.FullName)\$video"
