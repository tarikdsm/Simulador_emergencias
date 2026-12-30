<# Cronometra balança, sonda e reconstrução de linhas com -Headless.
   Sem esse parâmetro, mede sete percursos na tela do túnel.
   Use o projeto já importado pelo tools/setup.ps1.
#>
[CmdletBinding()]
param(
    [switch]$Headless,
    [ValidatePattern('^[1-9][0-9]*x[1-9][0-9]*$')]
    [string]$Resolution = '1600x900',
    [ValidateRange(0, 2)][int]$Quality = 1,
    [ValidateRange(1, 15)][int]$Repeat = 3,
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../.cache/bench')
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$mode = if ($Headless) { 'cpu' } else { 'gpu' }
$binary = (Resolve-Path -LiteralPath (Join-Path $root '.engine/Godot_v4.8-stable_win64_console.exe')).Path
$name = '{0}-tunnel-{1}-{2}' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'),$mode,$PID
$folder = New-Item -ItemType Directory -Path (Join-Path $OutputDirectory $name) -Force
$results = @()
foreach ($i in 1..$Repeat) {
    Write-Host "Ensaio $i/$Repeat ($mode)"
    $out = Join-Path $folder.FullName "run-$i.log"
    $err = Join-Path $folder.FullName "run-$i.err"
    $gdlog = Join-Path $folder.FullName "godot-$i.log"
    $flags = @('--path','game','--audio-driver','Dummy','--log-file',('"{0}"' -f $gdlog))
    if ($Headless) {
        $flags += '--headless'
    } else {
        $flags += @('--windowed','--position','12000,12000','--resolution',$Resolution,
            '--disable-vsync','--max-fps','0','--fixed-fps','60')
    }
    $flags += @('--script','res://tests/perf_tunnel.gd','--','--test','--profile',"--quality=$Quality")
    if (!$Headless) { $flags += '--gpu' }
    $game = Start-Process -FilePath $binary -ArgumentList $flags -WorkingDirectory $root -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $game.Handle
    if (!$game.WaitForExit(240000)) {
        $game.Kill()
        throw "Tempo esgotado. Veja $out"
    }
    $game.WaitForExit()
    $log = [IO.File]::ReadAllText($out) + [Environment]::NewLine + [IO.File]::ReadAllText($err)
    if ($game.ExitCode -ne 0 -or $log -match '(?m)^(SCRIPT ERROR:|ERROR:|FAIL )' -or
        $log -notmatch '(?m)^AUDIT_TUNNEL (\{.+\})') {
        throw "Falha no ensaio. Veja $out e $err"
    }
    $json = $Matches[1]
    $report = $json | ConvertFrom-Json
    if ($report.failures -or $report.physics_hz -ne 120 -or $report.rendered -eq [bool]$Headless) {
        throw "Relatorio invalido em $out"
    }
    if (!$Headless -and (($report.window_px -join 'x') -ne $Resolution -or $report.quality -ne $Quality)) {
        throw "Resolucao ou qualidade diferente da solicitada em $out"
    }
    $json | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $folder.FullName "run-$i.json")
    foreach ($entry in $report.phases.PSObject.Properties) {
        $phase = $entry.Value
        if ($Headless) {
            $results += [pscustomobject]@{
                Run = $i
                Phase = $entry.Name
                Step50_us = $phase.step_us.p50
                Step95_us = $phase.step_us.p95
                Step99_us = $phase.step_us.p99
                Direction95_us = $phase.direction_us.p95
                Snapshot95_us = $phase.snapshot_us.p95
                Probe95_us = $phase.probe_us.p95
                Flow95_us = $phase.normal_us.p95
                Dense95_us = $phase.dense_us.p95
            }
        } else {
            $results += [pscustomobject]@{
                Run = $i
                Phase = $entry.Name
                P50_ms = $phase.frame_ms.p50
                P95_ms = $phase.frame_ms.p95
                P99_ms = $phase.frame_ms.p99
                Max_ms = $phase.frame_ms.max
                Over50ms = $phase.over_50_ms
                Calls = $phase.draw_calls.p50
                Updates = $phase.flow_updates
                VideoMiB = [Math]::Round($phase.peak_video_mib)
            }
        }
    }
}
$results | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $folder.FullName 'summary.csv')
$results | Format-Table -AutoSize
Write-Host "Log, JSON e CSV em $($folder.FullName)"
