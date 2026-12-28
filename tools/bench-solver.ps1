# SPDX-License-Identifier: GPL-3.0-only
# Compara duas revisoes GDScript no mesmo processo Windows de distribuicao.
[CmdletBinding()]
param(
    [string]$Baseline = '517fb02',
    [string]$Candidate = 'WORKTREE',
    [ValidateRange(1,60)][int]$Pairs = 12,
    [ValidateRange(1,50)][int]$Cycles = 4,
    [ValidateRange(1,240)][int]$Block = 60,
    [ValidateRange(0,1000)][int]$Fuzz = 96,
    [string]$EngineDirectory
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
if (!$EngineDirectory) { $EngineDirectory = Join-Path $root '.engine' }
$engine = Join-Path $EngineDirectory 'Godot_v4.8-stable_win64_console.exe'
$template = Join-Path $EngineDirectory 'editor_data\export_templates\4.8.stable'
$tag = '{0}-{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'), $PID
$work = (New-Item -ItemType Directory -Force -Path (Join-Path $root ".cache\bench-solver\$tag")).FullName
$project = Join-Path $work 'project'
$utf8 = [Text.UTF8Encoding]::new($false)
foreach ($sub in 'base','candidate','world','tests','bench') {
    $null = New-Item -ItemType Directory -Path (Join-Path $project $sub) -Force
}
foreach ($exe in 'windows_release_x86_64.exe','windows_release_x86_64_console.exe') {
    if (!(Test-Path -LiteralPath (Join-Path $template $exe))) {
        throw 'Instale os modelos de exportacao com .\tools\setup.ps1 -ExportTemplates'
    }
}

function Copy-SolverModel([string]$Revision, [string]$Folder) {
    $source = $root
    $id = 'WORKTREE'
    if ($Revision -ne 'WORKTREE') {
        $id = git -C $root rev-parse --verify --end-of-options "$Revision^{commit}"
        if ($LASTEXITCODE) { throw "Revisao indisponivel: $Revision" }
        $zip = Join-Path $work "$Folder.zip"
        $source = Join-Path $work "$Folder-source"
        git -C $root archive --format=zip "--output=$zip" $id game/sim
        if ($LASTEXITCODE) { throw "Falha ao ler $Revision" }
        # Mesmo contrato no Windows PowerShell 5.1 e no PowerShell 7.
        if ($PSVersionTable.PSVersion.Major -lt 6) { Add-Type -AssemblyName System.IO.Compression.FileSystem }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $source)
    }
    # Os dois modelos precisam de nomes diferentes no cache de scripts.
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $source 'game/sim') -Filter '*.gd' -File) {
        $code = [IO.File]::ReadAllText($file.FullName).Replace('res://sim/', "res://$Folder/")
        [IO.File]::WriteAllText((Join-Path "$project\$Folder" $file.Name), $code, $utf8)
    }
    return $id
}

function Get-SolverMedian([double[]]$Values) {
    $sorted = @($Values | Sort-Object)
    $n = $sorted.Count
    return ($sorted[($n - 1) -shr 1] + $sorted[$n -shr 1]) * 0.5
}

$before = Copy-SolverModel $Baseline 'base'
$after = Copy-SolverModel $Candidate 'candidate'
foreach ($path in 'world\obstacles.gd','tests\sim_env.gd','bench\samples.gd') {
    Copy-Item -LiteralPath (Join-Path $root "game\$path") -Destination (Join-Path $project $path)
}
foreach ($name in 'cases.gd','runner.gd','pack.gd') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "bench-solver\$name") -Destination $project
}
[IO.File]::WriteAllText("$project\project.godot", @'
config_version=5
[application]
config/name="Serra do Vento - Benchmark"
run/main_scene="res://main.tscn"
[physics]
common/physics_ticks_per_second=120
'@, $utf8)
[IO.File]::WriteAllText("$project\main.tscn", @'
[gd_scene format=3]
[ext_resource type="Script" path="res://runner.gd" id="1"]
[node name="Solver" type="Node"]
script = ExtResource("1")
'@, $utf8)
# O template espera o manifesto mesmo quando o projeto nao usa class_name.
[IO.File]::WriteAllText("$project\empty.cfg", 'list=[]', $utf8)
Copy-Item -LiteralPath "$template\windows_release_x86_64.exe" -Destination "$work\Solver.exe"
Copy-Item -LiteralPath "$template\windows_release_x86_64_console.exe" -Destination "$work\Solver.console.exe"
& $engine --headless --path $project --log-file "$work\pack.log" --script res://pack.gd -- --test "$work\Solver.pck"
if ($LASTEXITCODE -ne 0) { throw "Falha ao montar o pacote em $work" }

$options = "--headless -- --test --pairs=$Pairs --cycles=$Cycles --block=$Block --fuzz=$Fuzz"
Write-Host "A = $before   B = $after"
Write-Host "Pasta de resultados em $work"
$oldData = $env:APPDATA
try {
    $env:APPDATA = (New-Item -ItemType Directory -Path "$work\appdata").FullName
    $job = Start-Process -FilePath "$work\Solver.console.exe" -WindowStyle Hidden -PassThru `
        -WorkingDirectory $work -ArgumentList $options -RedirectStandardOutput "$work\run.log" `
        -RedirectStandardError "$work\run.err"
    $null = $job.Handle
    $job.WaitForExit()
} finally {
    $env:APPDATA = $oldData
}
if ($job.ExitCode -ne 0 -or (Get-Item "$work\run.err").Length -or !(Test-Path "$work\result.json")) {
    throw "Verifique os registros de execucao em $work"
}
$data = [IO.File]::ReadAllText("$work\result.json") | ConvertFrom-Json
if (!$data.release -or $data.failures -or $data.pairs.Count -ne 7 * $Pairs) { throw 'Comparacao incompleta' }
$meta = [ordered]@{base=$before; candidate=$after; options=$options; cpu=$data.cpu; godot=$data.godot}
[IO.File]::WriteAllText("$work\run.json", ($meta | ConvertTo-Json), $utf8)
Write-Host "Passos verificados $($data.steps), campos comuns $($data.fields), conversoes $($data.conversions)"
if ($data.omitted.Count) { Write-Warning ("Campos sem equivalente: " + ($data.omitted -join ', ')) }
$rows = foreach ($group in $data.pairs | Group-Object route) {
    $cases = $group.Group
    $deltas = @($cases | ForEach-Object { 100.0 * ($_.b.p95 / $_.a.p95 - 1.0) })
    [PSCustomObject]@{
        Route = $group.Name
        Pairs = $cases.Count
        Steps = $cases[0].a.count
        A50 = Get-SolverMedian ($cases | ForEach-Object { $_.a.p50 })
        B50 = Get-SolverMedian ($cases | ForEach-Object { $_.b.p50 })
        A95 = Get-SolverMedian ($cases | ForEach-Object { $_.a.p95 })
        B95 = Get-SolverMedian ($cases | ForEach-Object { $_.b.p95 })
        A99 = Get-SolverMedian ($cases | ForEach-Object { $_.a.p99 })
        B99 = Get-SolverMedian ($cases | ForEach-Object { $_.b.p99 })
        Delta95Pct = [Math]::Round((Get-SolverMedian $deltas),2)
        Wins95 = @($deltas | Where-Object { $_ -lt 0 }).Count
    }
}
$csv = @{ LiteralPath = "$work\summary.csv"; Encoding = 'UTF8' }
if ($PSVersionTable.PSVersion.Major -lt 6) { $csv.NoTypeInformation = $true }
$rows | Export-Csv @csv
$rows | Format-Table Route,A50,B50,A95,B95,Delta95Pct,Wins95 -AutoSize
