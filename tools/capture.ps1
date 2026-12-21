<#
Renders Commit Grove at fixed practice days into captures\<Label>\ and, with -Perf,
measures CPU, GPU and memory while the last state stays on screen.
Godot's user folder is redirected into the output folder, so your real practice save is never touched.

  .\tools\capture.ps1 -Label before
  .\tools\capture.ps1 -Label after -States '0:Oak,186:Oak' -Rows 216 -Perf
#>
param(
  [string]$Label = (Get-Date -Format 'yyyyMMdd-HHmmss'),
  [string]$States = '0:Oak,58:Oak,59:Oak,60:Oak,186:Oak,186:Cherry,186:Pine',
  [int]$Rows = 270,
  [switch]$Perf,
  [switch]$Baseline,
  [switch]$ShowControls,
  [string]$Godot = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Godot_v4.7.2-stable_win64.exe')
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$project = if ($Baseline) { 'captures\baseline\game' } else { 'game' }
if (-not (Test-Path -LiteralPath (Join-Path $root "$project\project.godot"))) { throw "Missing Godot project $project" }
$out = Join-Path $root "captures\$Label"
New-Item -ItemType Directory -Force (Join-Path $out 'appdata') | Out-Null
$env:APPDATA = Join-Path $out 'appdata'
$hold = if ($Perf) { 14 } else { 0 }
$log = Join-Path $out 'log.txt'
$errors = Join-Path $out 'errors.txt'
$controls = if ($ShowControls) { 'show' } else { 'hide' }
$argv = @('--path', (Join-Path $root $project), '--script', 'res://tools/capture.gd', '--', $out, $States, "$hold", "$Rows", $controls)
$p = Start-Process $Godot -WindowStyle Hidden -ArgumentList $argv -PassThru -RedirectStandardOutput $log -RedirectStandardError $errors

if ($Perf) {
  while (-not $p.HasExited -and -not (Select-String -Path $log -Pattern '^HOLD' -Quiet -ErrorAction SilentlyContinue)) {
    Start-Sleep -Milliseconds 300
  }
  if (-not $p.HasExited) {
    Start-Sleep 2
    $p.Refresh(); $cpuStart = $p.TotalProcessorTime; $clockStart = Get-Date
    $gpu = Get-Counter "\GPU Engine(pid_$($p.Id)_*)\Utilization Percentage" -SampleInterval 1 -MaxSamples 8 -ErrorAction SilentlyContinue
    $p.Refresh(); $cpuEnd = $p.TotalProcessorTime; $clockEnd = Get-Date
    $oneCore = ($cpuEnd - $cpuStart).TotalSeconds / ($clockEnd - $clockStart).TotalSeconds * 100
    $gpuAverage = ($gpu.CounterSamples | Group-Object Timestamp |
      ForEach-Object { ($_.Group | Measure-Object CookedValue -Sum).Sum } | Measure-Object -Average).Average
    $perfLine = 'PERF cpu_percent_of_one_core={0:N1} cpu_percent_of_machine={1:N2} gpu_percent={2:N1} memory_MB={3:N0}' -f `
      $oneCore, ($oneCore / [Environment]::ProcessorCount), $gpuAverage, ($p.WorkingSet64 / 1MB)
  }
}
$p.WaitForExit()
if ($perfLine) { Add-Content $log $perfLine }
Get-Content $log | Select-String '^(SHOT|PERF)'
Get-Content $errors | Select-Object -First 10
