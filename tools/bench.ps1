<# Run a reproducible off-screen GPU benchmark from Windows PowerShell.
   .\tools\bench.ps1 -Mode Forest -Repeat 3
   .\tools\bench.ps1 -Executable .\build\windows\SerraDoVento.exe -Repeat 3
#>
[CmdletBinding()]
param(
    [ValidateSet('Game', 'Forest', 'Terrain', 'Cells', 'Trace', 'Meteor', 'Hazards')]
    [string]$Mode = 'Game',
    [string]$Executable,
    [ValidatePattern('^[1-9][0-9]*x[1-9][0-9]*$')]
    [string]$Resolution = '1920x1080',
    [ValidateRange(0, 2)][int]$Quality = 1,
    [ValidateRange(1, 30)][int]$Repeat = 1,
    [ValidateRange(0, 300)][int]$Warmup = 10,
    [ValidateRange(1, 300)][int]$Seconds = 12,
    [ValidateRange(-1, 15)][int]$GpuIndex = -1,
    [switch]$NoGroundShade,
    [switch]$FarRoute,
    [switch]$NoEffects,
    [switch]$NoDamageView
)

$ErrorActionPreference = 'Stop'
if ($NoGroundShade -and $Mode -ne 'Forest') { throw '-NoGroundShade requires -Mode Forest.' }
if ($FarRoute -and $Mode -notin 'Forest', 'Terrain') { throw '-FarRoute requires -Mode Forest or Terrain.' }
if (($NoEffects -or $NoDamageView) -and $Mode -ne 'Trace') { throw '-NoEffects and -NoDamageView require -Mode Trace.' }
if ($Mode -eq 'Meteor' -and $Seconds -lt 7) { throw '-Mode Meteor requires at least 7 seconds per phase.' }
if ($Mode -eq 'Hazards') {
    if (!$PSBoundParameters.ContainsKey('Seconds')) { $Seconds = 32 }
    if ($Seconds -lt 8) { throw '-Mode Hazards requires at least 8 seconds per phase.' }
}
$root = Split-Path -Parent $PSScriptRoot
if ($Executable) {
    if ($Mode -notin 'Game', 'Meteor', 'Hazards') { throw 'The exported executable supports Game, Meteor and Hazards modes only.' }
    $binary = (Resolve-Path -LiteralPath $Executable).Path
} else {
    $binary = (Resolve-Path -LiteralPath (Join-Path $root '.engine\Godot_v4.8-stable_win64.exe')).Path
}
$runName = '{0}-{1}-{2}' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'), $Mode, $PID
$folder = New-Item -ItemType Directory -Path (Join-Path $root ".cache\bench\$runName") -Force
$results = @()
for ($iteration = 1; $iteration -le $Repeat; $iteration++) {
    $report = Join-Path $folder.FullName "run-$iteration.json"
    $log = Join-Path $folder.FullName "run-$iteration.log"
    $engineArgs = @('--windowed', '--position', '12000,12000', '--resolution', $Resolution,
        '--disable-vsync', '--max-fps', '0', '--audio-driver', 'Dummy', '--log-file', ('"{0}"' -f $log))
    if (!$Executable) { $engineArgs += @('--path', 'game') }
    if ($GpuIndex -ge 0) { $engineArgs += @('--gpu-index', $GpuIndex) }
    $options = @('--test', '--benchmark', "--bench-warmup=$Warmup", "--bench-seconds=$Seconds",
        "--quality=$Quality", ('"--bench-output={0}"' -f $report))
    if ($Mode -eq 'Meteor') { $options += '--bench-meteor' }
    if ($Mode -eq 'Hazards') { $options += '--bench-hazards' }
    if ($Mode -in 'Forest', 'Terrain') {
        $engineArgs += @('--script', 'res://tests/perf_forest.gd')
        if ($Mode -eq 'Terrain') { $options += '--without-trees' }
        if ($NoGroundShade) { $options += '--without-shade' }
        if ($FarRoute) { $options += '--far-route' }
    }
    if ($Mode -eq 'Cells') {
        $engineArgs += @('--script', 'res://tests/perf_multimesh.gd')
        if ($iteration % 2 -eq 0) { $options += '--reverse' }
    }
    if ($Mode -eq 'Trace') {
        $engineArgs += @('--script', 'res://tests/perf_impact.gd')
        if ($NoEffects) { $options += '--without-effects' }
        if ($NoDamageView) { $options += '--without-damage-view' }
    }
    $arguments = $engineArgs + '--' + $options
    Write-Host "Running $Mode ($iteration/$Repeat) at $Resolution"
    $game = Start-Process -FilePath $binary -WorkingDirectory $root -WindowStyle Hidden -PassThru -ArgumentList $arguments
    $peak = 0L
    while (!$game.WaitForExit(500)) {
        $game.Refresh()
        if (!$game.HasExited) { $peak = [Math]::Max($peak, $game.PeakWorkingSet64) }
    }
    if ($game.ExitCode -ne 0 -or !(Test-Path -LiteralPath $report)) {
        throw "Benchmark failed or was interrupted. Check $log"
    }
    if ((Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern '^(SCRIPT )?ERROR:' -Quiet)) {
        throw "Godot reported an error. Check $log"
    }
    $data = Get-Content -Raw -LiteralPath $report | ConvertFrom-Json
    if (!$data.rendered -or !$data.scripted -or $data.total.draw_calls.max -le 0) {
        throw "No scripted GPU frames in $report"
    }
    if (($data.window_px -join 'x') -ne $Resolution) {
        throw "Requested $Resolution, got $($data.window_px -join 'x'). Check $report"
    }
    if ($Mode -ne 'Cells' -and $data.context.quality -ne $Quality) {
        throw "Requested quality $Quality, got $($data.context.quality). Check $report"
    }
    if ($Mode -in 'Game', 'Trace' -and $Seconds -ge 4 -and (!$data.phases.impact.events.damage -or !$data.phases.impact.events.crash)) {
        throw "The impact route ended without the expected damage and crash. Check $report"
    }
    if ($Mode -eq 'Meteor') {
        foreach ($name in 'control', 'meteor', 'meteor_cockpit') {
            if (!$data.phases.$name.strike.valid) { throw "Missing or invalid meteor phase $name in $report" }
        }
    }
    if ($Mode -eq 'Hazards') {
        foreach ($name in 'hail', 'hail_cockpit', 'microburst', 'microburst_cockpit') {
            $control = "${name}_control"
            if (!$data.phases.$name.weather.valid -or !$data.phases.$control.weather.valid) {
                throw "Missing or invalid hazard pair $name in $report"
            }
        }
    }
    Write-Host "$($data.gpu) / $($data.renderer) / $($data.driver) / $($data.build)"
    foreach ($phase in $data.phases.PSObject.Properties) {
        $v = $phase.Value
        $row = [PSCustomObject]@{
            Run = $iteration
            Phase = $phase.Name
            FPS = [Math]::Round($v.fps, 1)
            P50 = [Math]::Round($v.frame_ms.p50, 2)
            P95 = [Math]::Round($v.frame_ms.p95, 2)
            P99 = [Math]::Round($v.frame_ms.p99, 2)
            GPU95 = $v.render_gpu_ms.p95
            CPU95 = $v.render_cpu_ms.p95
            Physics95 = $v.physics_step_ms.p95
            Over50ms = $v.over_50_ms
            Slowest = [Math]::Round($v.frame_ms.max, 2)
            DrawCompilations = $v.pipeline_compilations.draw
            SurfaceCompilations = $v.pipeline_compilations.surface
            DrawCalls = [Math]::Round($v.draw_calls.mean)
            Primitives = [Math]::Round($v.primitives.mean)
            VideoMiB = [Math]::Round($v.peak_video_mib)
            ProcessMiB = [Math]::Round($peak / 1MB)
        }
        if ($Mode -eq 'Meteor') {
            $row | Add-Member -NotePropertyMembers @{
                ImpactP95 = $v.strike.impact.frame_ms.p95
                ImpactMax = $v.strike.impact.frame_ms.max
                EventStep = $v.strike.event_step_ms
                EventToDraw = $v.strike.event_to_post_draw_ms
                NextFrame = $v.strike.following_frame_ms
                ImpactDrawCompilations = $v.strike.impact_deltas.draw
            }
        }
        if ($Mode -eq 'Hazards') {
            $row | Add-Member -NotePropertyMembers @{
                OnsetToDraw = $v.weather.points.onset.to_draw_ms
                FirstHitToDraw = $v.weather.points.first_hit.to_draw_ms
                FirstGlassToDraw = $v.weather.points.first_glass.to_draw_ms
                PeakP95 = $v.weather.peak.frame_ms.p95
                ControlPeakP95 = $v.weather.control_peak.frame_ms.p95
                HailHits = $v.weather.hail_hits
                GlassMarks = $v.weather.glass_marks
                WingMarks = $v.weather.wing_marks
                ActiveDrawCompilations = $v.weather.active_compilations.draw
            }
        }
        $results += $row
    }
}
$csvOptions = @{ Path = (Join-Path $folder.FullName 'summary.csv'); Encoding = 'UTF8' }
if ($PSVersionTable.PSVersion.Major -lt 6) { $csvOptions.NoTypeInformation = $true }
$results | Export-Csv @csvOptions
$results | Format-Table -AutoSize
Write-Host "Logs, JSON and CSV in $($folder.FullName)"
