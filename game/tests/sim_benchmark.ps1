# SPDX-License-Identifier: GPL-3.0-only
# Duas pequenas exportações temporárias. Mantém os pacotes do jogo intactos.
param(
    [string]$Baseline = "c2643873574dee18a095f32357a3eeee0f3a7222",
    [ValidateRange(1, 11)][int]$Runs = 3
)
$ErrorActionPreference = "Stop"
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "../..")).Path
$godot = Join-Path $root ".engine/Godot_v4.8-stable_win64_console.exe"
$work = Join-Path $root ".cache/sim_benchmark"
$reference = git -C $root rev-parse --verify --end-of-options "$Baseline^{commit}"
if ($LASTEXITCODE -ne 0) { throw "Revisão de referência indisponível." }

function Write-ProfileSource([string]$Path, [string]$Body) {
    [IO.File]::WriteAllText($Path, $Body, [Text.UTF8Encoding]::new($false))
}

function New-SimulationProfile([string]$Name) {
    $project = Join-Path $work "$Name/project"
    $bin = Join-Path $work "$Name/bin"
    foreach ($directory in @($bin, "$project/sim", "$project/tests", "$project/world")) {
        [void][IO.Directory]::CreateDirectory($directory)
    }
    if ($Name -eq "base") {
        $paths = git -C $root ls-tree -r --name-only $reference -- game/sim/
        foreach ($path in $paths) {
            if ($path -like "game/sim/*.gd") {
                $text = git -C $root show "${reference}:$path"
                if ($LASTEXITCODE -ne 0) { throw "Falha ao ler $path da referência." }
                Write-ProfileSource (Join-Path $project $path.Substring(5)) ($text -join "`n")
            }
        }
    } else {
        Copy-Item -Path "$root/game/sim/*.gd" -Destination "$project/sim"
    }
    Copy-Item -LiteralPath "$root/game/world/obstacles.gd" -Destination "$project/world"
    Copy-Item -LiteralPath "$PSScriptRoot/sim_env.gd", "$PSScriptRoot/sim_benchmark.gd" -Destination "$project/tests"
    Write-ProfileSource "$project/project.godot" @'
config_version=5
[application]
config/name="Serra do Vento Benchmark"
run/main_scene="res://profile.tscn"
[physics]
common/physics_ticks_per_second=120
'@
    Write-ProfileSource "$project/profile.tscn" @'
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://tests/sim_benchmark.gd" id="1"]
[node name="Profile" type="Node"]
script = ExtResource("1")
'@
    Write-ProfileSource "$project/export_presets.cfg" @'
[preset.0]
name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path="../bin/Profile.exe"
script_export_mode=2
[preset.0.options]
debug/export_console_wrapper=2
binary_format/architecture="x86_64"
application/modify_resources=false
codesign/enable=false
'@
    & $godot --headless --path $project --import --log-file "$work/$Name/import.log" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Falha ao importar $project." }
    & $godot --headless --path $project --export-release Windows --log-file "$work/$Name/export.log" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Falha ao exportar $project." }
}

New-SimulationProfile "base"
New-SimulationProfile "current"
$samples = @{}
foreach ($index in 1..$Runs) {
    $order = if ($index % 2) { @("base", "current") } else { @("current", "base") }
    foreach ($version in $order) {
        $exe = Join-Path $work "$version/bin/Profile.console.exe"
        $log = Join-Path $work "$version/run-$index.log"
        $lines = & $exe --headless --quit-after 2 --log-file $log
        $result = $lines | Where-Object { $_ -like "SIM_BENCH *" }
        if ($LASTEXITCODE -ne 0 -or -not $result) { throw "Falha ao executar $exe. Consulte $log" }
        $record = $result.Substring(10) | ConvertFrom-Json
        Write-Output "$version $index $result"
        foreach ($scenario in $record.PSObject.Properties.Name) {
            if (-not $record.$scenario.release) { throw "O executável requer o template de distribuição." }
            if (-not $record.$scenario.valid) { throw "Trajetória inválida em $version/$scenario." }
            if ($version -eq "current" -and -not $record.$scenario.structure) { throw "Modelo flexível ausente." }
            $samples["$version/$scenario"] += @($record.$scenario.p95_us)
        }
    }
}

$failed = $false
foreach ($scenario in $record.PSObject.Properties.Name) {
    $baselineP95 = @($samples["base/$scenario"] | Sort-Object)[[int][Math]::Floor($Runs / 2)]
    $newP95 = @($samples["current/$scenario"] | Sort-Object)[[int][Math]::Floor($Runs / 2)]
    $delta = $newP95 - $baselineP95
    Write-Output "$scenario p95_us base=$baselineP95 current=$newP95 delta=$delta"
    if ($delta -gt 350) { $failed = $true }
}
if ($failed) { throw "Acréscimo de p95 acima de 350 µs em pelo menos um cenário." }
