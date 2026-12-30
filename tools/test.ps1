[CmdletBinding()]
param([switch]$Quick, [switch]$NoImport, [switch]$BothTerrains)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$engine = Join-Path $root '.engine/Godot_v4.8-stable_win64_console.exe'
if (!$NoImport -or !(Test-Path -LiteralPath $engine)) {
    & (Join-Path $PSScriptRoot 'setup.ps1')
}
$logs = Join-Path $root ('.cache/tests/{0}-{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'), $PID)
$null = New-Item -ItemType Directory -Path $logs -Force
$failed = [Collections.Generic.List[string]]::new()
$timer = [Diagnostics.Stopwatch]::StartNew()

function Invoke-FlightCheck {
    param([string]$Scene, [string]$Expected, [string[]]$Options = @(), [string]$Suffix = '')
    $id = "$Scene$Suffix"
    $out = Join-Path $logs "$id.log"
    $err = Join-Path $logs "$id.err"
    # The cache comparison alone advances 618 display frames. Tests end
    # themselves, while the wall clock timeout below handles stuck tests.
    $flags = @('--headless','--path','game','--quit-after','4800','--script',"res://tests/$Scene.gd")
    if ($Options.Count -gt 0) { $flags += @('--') + $Options }
    $start = $timer.Elapsed.TotalSeconds
    $run = Start-Process -FilePath $engine -ArgumentList $flags -WorkingDirectory $root -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    # Hold a handle while waiting so Windows PowerShell 5.1 retains ExitCode.
    $null = $run.Handle
    if (!$run.WaitForExit(240000)) {
        $run.Kill()
        $failed.Add($id)
        Write-Host "TIMEOUT $id"
        return
    }
    $run.WaitForExit()
    $log = [IO.File]::ReadAllText($out) + [Environment]::NewLine + [IO.File]::ReadAllText($err)
    $seconds = $timer.Elapsed.TotalSeconds - $start
    if ($run.ExitCode -ne 0 -or $log -notmatch $Expected -or $log -match '(?m)^(SCRIPT ERROR:|ERROR:|FAIL |FALHA )') {
        $failed.Add($id)
        Write-Host ("FAIL {0} (exit {1})" -f $id,$run.ExitCode) -ForegroundColor Red
        ($log -split "[\r\n]+") | Where-Object { $_ -match 'ERROR|FAIL|FALHA|res://|failures|falhas' } | Select-Object -First 8 | Write-Host
    } else {
        $message = (($log -split "[\r\n]+") | Where-Object { $_ -match $Expected } | Select-Object -Last 1)
        if ($message.Length -gt 230 -and $message -match '^(AUDIT_\w+) (\{.+\})$') {
            $auditId = $Matches[1]
            $data = $Matches[2] | ConvertFrom-Json
            $message = "$auditId failures=$($data.failures)"
        }
        Write-Host ('OK   {0,-23} {1,6:N1}s    {2}' -f $id,$seconds,$message)
    }
}

Invoke-FlightCheck 'sim_validation' 'SIMULATION .+failures=0'
if ($Quick) { Invoke-FlightCheck 'sim_envelope' 'ENVELOPE .+failures=0' }
else { Invoke-FlightCheck 'sim_envelope' 'ENVELOPE .+failures=0' @('completo') }
if ($Quick) { Invoke-FlightCheck 'sim_empennage' 'EMPENNAGE .+failures=0' }
else { Invoke-FlightCheck 'sim_empennage' 'EMPENNAGE .+failures=0' @('completo') }
Invoke-FlightCheck 'sim_thermal' 'THERMAL .+failures=0'
Invoke-FlightCheck 'sim_occupant' 'OCCUPANT .+failures=0'
Invoke-FlightCheck 'occupant_trace' 'OCCUPANT_TRACE .+failures=0' @('--test')
if ($Quick) { Invoke-FlightCheck 'maneuver_audit' 'MANEUVERS .+failures=0' }
else { Invoke-FlightCheck 'maneuver_audit' 'MANEUVERS .+failures=0 completo=true' @('completo') }
if ($Quick) { Invoke-FlightCheck 'sim_tunnel' 'TUNNEL .+failures=0' }
else { Invoke-FlightCheck 'sim_tunnel' 'TUNNEL .+failures=0' @('--jet-skin') }
Invoke-FlightCheck 'lab_conditions' 'LAB_CONDITIONS .+failures=0'
if ($Quick) { Invoke-FlightCheck 'lab_sequence' 'LAB_SEQUENCE .+failures=0' @('--test') }
else { Invoke-FlightCheck 'lab_sequence' 'LAB_SEQUENCE .+failures=0' @('--test','completo') }
Invoke-FlightCheck 'sim_lifting' 'LIFTING .+failures=0'
if ($Quick) { Invoke-FlightCheck 'flow_slice' 'FLOW_SLICE .+failures=0' }
else { Invoke-FlightCheck 'flow_slice' 'FLOW_SLICE .+failures=0' @('--volume') }
Invoke-FlightCheck 'sim_projection' 'PROJECTION .+failures=0'
if ($Quick) {
    Invoke-FlightCheck 'jet_volume' 'JET_VOLUME .+failures=0'
    Invoke-FlightCheck 'flow_csv' 'FLOW_CSV .+failures=0' @('--test')
} else {
    Invoke-FlightCheck 'jet_volume' 'JET_VOLUME .+failures=0' @('--matrix')
    Invoke-FlightCheck 'flow_csv' 'FLOW_CSV .+failures=0' @('--test','--volume')
}
if (!$Quick) {
    Invoke-FlightCheck 'volume_play' 'VOLUME_PLAY .+failures=0' @('--test')
    Invoke-FlightCheck 'flow_compare' 'COMPARE_FLOW .+failures=0' @('--test','--jet')
}
Invoke-FlightCheck 'volume_export' 'VOLUME_EXPORT .+failures=0' @('--test')
Invoke-FlightCheck 'lab_controls' 'LAB_CONTROLS .+failures=0' @('--test')
Invoke-FlightCheck 'lab_model_cad' 'CAD_MODELS .+failures=0' @('--test')
Invoke-FlightCheck 'lab_model_import' 'CAD_IMPORT .+failures=0' @('--test')
if ($Quick) {
    Invoke-FlightCheck 'lab_model_test' 'LAB_MODEL .+failures=0' @('--test')
} else {
    Invoke-FlightCheck 'lab_model_test' 'LAB_MODEL .+failures=0' @('--test','--flow-sweep')
}
Invoke-FlightCheck 'sim_structure' 'STRUCTURE .+failures=0'
Invoke-FlightCheck 'sim_airframe' 'AIRFRAME .+failures=0'
Invoke-FlightCheck 'sim_contact' 'CONTACT .+failures=0'
Invoke-FlightCheck 'sim_meteor' 'METEOR .+failures=0'
Invoke-FlightCheck 'sim_hazards' 'HAZARDS .+failures=0'
Invoke-FlightCheck 'sim_propulsion' 'PROPULSION .+failures=0'
Invoke-FlightCheck 'sim_shaft' 'SHAFT .+failures=0'
Invoke-FlightCheck 'prop_wake' 'PROP_WAKE .+failures=0'
Invoke-FlightCheck 'sim_wet' 'WET .+failures=0'
if ($Quick) {
    Invoke-FlightCheck 'sim_water' 'WATER .+failures=0'
} else {
    Invoke-FlightCheck 'sim_water' 'WATER .+failures=0' @('matrix','stress')
}
Invoke-FlightCheck 'world_validation' 'WORLD .+failures=0'
Invoke-FlightCheck 'fleet_validation' 'FLEET .+failures=0'
Invoke-FlightCheck 'farm_validation' 'FAZENDA .+ 0 erros'
Invoke-FlightCheck 'weather_validation' 'WEATHER .+failures=0'
Invoke-FlightCheck 'night_validation' 'LIGHTS .+failures=0'
Invoke-FlightCheck 'audio_validation' 'SOUND .+failures=0'
Invoke-FlightCheck 'impact_sound' 'IMPACT_SOUND .+failures=0'
Invoke-FlightCheck 'meteor_sound' 'METEOR_SOUND .+failures=0' @('--test')
Invoke-FlightCheck 'sim_routes' 'ROUTES failures=0' @('populated')
Invoke-FlightCheck 'plane_validation' 'PT-SDV .+ 0 erros'
Invoke-FlightCheck 'plane_crew' 'Piloto .+ 0 erros'
Invoke-FlightCheck 'plane_night' 'Luzes PT-SDV .+ 0 erros'
Invoke-FlightCheck 'plane_frame' 'C.lula do PT-SDV .+ 0 erros'
Invoke-FlightCheck 'plane_perforation' 'Asa PT-SDV .+ 0 erros'
Invoke-FlightCheck 'plane_wreck' 'Avarias visuais .+ 0 erros'
Invoke-FlightCheck 'crush_review' 'CRUSH .+failures=0' @('--test')
Invoke-FlightCheck 'hud_validation' 'HUD .+ 0 falhas'
Invoke-FlightCheck 'view_attitude' 'VIEW .+failures=0'
Invoke-FlightCheck 'control_gust' 'CONTROL_GUST .+failures=0'
Invoke-FlightCheck 'occupant_play' 'OCCUPANT_PLAY .+failures=0' @('--test')
if (!$Quick) { Invoke-FlightCheck 'occupant_show' 'PILOT_FILM .+ok=true' @('--test') }
Invoke-FlightCheck 'play_input' 'PILOT .+failures=0' @('--test')
Invoke-FlightCheck 'tunnel_play' 'WIND_LAB .+failures=0' @('--test')
Invoke-FlightCheck 'tunnel_archive' 'CONDITIONS_UI .+failures=0' @('--test')
Invoke-FlightCheck 'tunnel_replay' 'TUNNEL_REPLAY .+failures=0' @('--test')
Invoke-FlightCheck 'sequence_play' 'SEQUENCE_UI .+failures=0' @('--test')
Invoke-FlightCheck 'play_usability' 'USABILIDADE .+falhas=0' @('--test')
Invoke-FlightCheck 'recorder_test' 'RECORDER .+failures=0'
Invoke-FlightCheck 'archive_validation' 'ARCHIVE .+failures=0' @('--test')
Invoke-FlightCheck 'archive_demo' 'EXAMPLE failures=0' @('--test')
Invoke-FlightCheck 'archive_studies' 'STUDIES .+failures=0' @('--test')
if ($Quick) { Invoke-FlightCheck 'force_interval' 'INTERVAL checks=.+failures=0' @('--test') }
else { Invoke-FlightCheck 'force_interval' 'INTERVAL checks=.+failures=0' @('--test','--all') }
Invoke-FlightCheck 'archive_play' 'LIBRARY .+failures=0' @('--test')
Invoke-FlightCheck 'perf_checkpoint' 'CHECKPOINT .+failures=0' @('--test')
Invoke-FlightCheck 'soil_validation' 'SOIL .+failures=0'
Invoke-FlightCheck 'sim_inertia' 'INERTIA .+failures=0'
Invoke-FlightCheck 'perf_samples' 'SAMPLES .+failures=0'
if (!$Quick) {
    Invoke-FlightCheck 'sim_response' 'RESPONSE .+failures=0'
    Invoke-FlightCheck 'sim_stress' 'STRESS .+failures=0'
    Invoke-FlightCheck 'auxiliary' 'AUXILIARY .+failures=0'
    Invoke-FlightCheck 'fragment_test' 'FRAGMENT .+failures=0' @('--test')
    Invoke-FlightCheck 'view_obstructions' 'OBSTRUCTION .+failures=0' @('--test')
    Invoke-FlightCheck 'perf_fragment_rest' 'SUPPORT .+failures=0' @('--test','--slopes')
    Invoke-FlightCheck 'perf_tunnel' 'AUDIT_TUNNEL .+"failures":0' @('--test')
    Invoke-FlightCheck 'taxi_route' 'T.XI .+falhas=0' @('--test')
    Invoke-FlightCheck 'taxi_route' 'T.XI .+falhas=0' @('--test','atraso') '-lag'
    Invoke-FlightCheck 'perf_obstacles' 'OBSTACLES .+failures=0'
    Invoke-FlightCheck 'perf_contacts' 'AGL=7 filtered=true'
    Invoke-FlightCheck 'perf_replay' 'REPLAY failures=0'
    Invoke-FlightCheck 'perf_forest_cache' 'AUDIT_LAYERS .+"failures":0' @('--test')
    Invoke-FlightCheck 'perf_meteor' 'AUDIT_METEOR .+"failures":0' @('--test')
    Invoke-FlightCheck 'perf_hazards' 'AUDIT_HAZARDS .+"failures":0' @('--test')
    Invoke-FlightCheck 'perf_phases' 'PHASES failures=0' @('--test')
    Invoke-FlightCheck 'gameplay_routes' 'JOGABILIDADE +rotas=11 +falhas=0' @('populated')
    Invoke-FlightCheck 'diversions' 'DIVERSIONS .+failures=0' @('populated')
    Invoke-FlightCheck 'brazil' 'BRASIL .+falhas=0' @('populated')
    Invoke-FlightCheck 'meteor_route' 'METEOR_ROUTE .+failures=0' @('matrix','masses')
    Invoke-FlightCheck 'hazard_routes' 'HAZARD_ROUTES .+failures=0' @('populated')
    Invoke-FlightCheck 'hazard_play' 'HAZARD_PLAY .+failures=0' @('--test')
    if ($BothTerrains) {
        Invoke-FlightCheck 'gameplay_routes' 'BIRD_LANDING .+failures=0' @('populated','margens-8') '-bird'
        Invoke-FlightCheck 'gameplay_routes' 'JOGABILIDADE +rotas=11 +falhas=0' @() '-bare'
        Invoke-FlightCheck 'diversions' 'DIVERSIONS .+failures=0' @() '-bare'
        Invoke-FlightCheck 'brazil' 'BRASIL .+falhas=0' @() '-bare'
        Invoke-FlightCheck 'meteor_route' 'METEOR_ROUTE .+failures=0' @('bare') '-bare'
        Invoke-FlightCheck 'hazard_routes' 'HAZARD_ROUTES .+failures=0' @() '-bare'
    }
}
Write-Host ('Total {0:N1}s. Logs {1}' -f $timer.Elapsed.TotalSeconds,$logs)
if ($failed.Count -gt 0) { throw ('Ensaios com falha: ' + ($failed -join ', ')) }
