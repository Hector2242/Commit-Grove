param([string]$Godot)
$ErrorActionPreference = 'Stop'
$originalData = $env:APPDATA
$originalLocal = $env:LOCALAPPDATA
$work = Join-Path ([IO.Path]::GetTempPath()) ('GroveCheck-' + [guid]::NewGuid().ToString('N'))
Push-Location (Join-Path $PSScriptRoot '..\..')
try {
    New-Item -ItemType Directory -Path $work | Out-Null
    $env:APPDATA = $work
    $env:LOCALAPPDATA = $work
    $compiler = "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    $exe = Join-Path $work 'Check.exe'
    & $compiler /nologo /target:exe /platform:x64 /optimize+ /main:CommitGrove.WallpaperTests /win32manifest:desktop\CommitGrove.manifest /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll /r:Microsoft.CSharp.dll "/out:$exe" desktop\*.cs desktop\tests\WallpaperTests.cs
    if ($LASTEXITCODE -ne 0) { throw 'Test compilation failed' }
    $arguments = @()
    if ($Godot) { $arguments += (Resolve-Path -LiteralPath $Godot).Path }
    $lines = & $exe @arguments | ForEach-Object { Write-Host $_; $_ }
    if ($LASTEXITCODE -ne 0) { throw 'Desktop checks failed' }
    if ($Godot) {
        if ($lines -match 'ERROR:|SCRIPT ERROR') { throw 'Godot reported an error' }
        foreach ($mode in 'classic', 'native', 'sharp') {
            if (!($lines -match "^Wallpaper quality=$mode ")) { throw "Missing quality mode $mode" }
        }
        Write-Host "PASS  Quality changes reach the running renderer with the frame rate unchanged"
        $modes = @($lines | Where-Object { $_ -match '^Wallpaper lighting=' } | ForEach-Object { ($_ -split '=')[1] })
        if (($modes -join ',') -ne 'day,night,dawn,morning,golden,sunset,fast,local') { throw "Unexpected lighting sequence $modes" }
        Write-Host 'PASS  All lighting modes reach the running renderer without restarting'
        $days = @($lines | Where-Object { $_ -match '^Wallpaper preview=' } | ForEach-Object { ($_ -split '[= ]')[2] })
        if (($days -join ',') -ne '150,200,0,-1') { throw "Unexpected day previews $days" }
        Write-Host 'PASS  Live tray commands preview days 150, 200 and 0 and return to saved progress'
        # The separate preview fixture also runs at 60. Only the two
        # attachment fixtures above it exercise the pause and FPS sequence.
        $previewStart = [array]::IndexOf($lines, 'PASS  offscreen renderer started')
        if ($previewStart -lt 1) { throw 'Preview fixture did not run' }
        $limits = $lines[0..($previewStart - 1)]
        foreach ($views in 1, 2) {
            $events = @($limits | Where-Object { $_ -match "^Wallpaper fps=(60|0|15|90|1000) views=$views " })
            if ($events.Length -ne 5 -or $events[0] -notmatch 'fps=60 .*rendering=true' -or
                $events[1] -notmatch 'fps=0 .*world_time=([\d.]+) rendering=false') { throw "Invalid pause for $views views" }
            $clock = $Matches[1]
            if ($events[2] -notmatch 'fps=15 .*world_time=([\d.]+) rendering=true' -or $Matches[1] -ne $clock) {
                throw "Simulation ran during pause for $views views"
            }
            if ($events[3] -notmatch 'fps=90 .*rendering=true' -or $events[4] -notmatch 'fps=1000 .*rendering=true') {
                throw "High frame limits failed for $views views"
            }
            Write-Host "PASS  Render loop and world clock stopped and resumed for $views views"
        }
    }
} finally {
    $env:APPDATA = $originalData
    $env:LOCALAPPDATA = $originalLocal
    Pop-Location
    $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    $dir = [IO.Path]::GetFullPath($work)
    if ([IO.Path]::GetDirectoryName($dir) -eq $temp -and [IO.Path]::GetFileName($dir) -match '^GroveCheck-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
}
