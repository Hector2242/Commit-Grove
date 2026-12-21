<#
  Record the default grove in a fresh Practice profile, with all controls hidden.
  Run .\tools\record_clip.ps1 compare [-Baseline], single, late, or wildlife.
  -Baseline uses the frozen Godot project in captures\baseline\game.
  Supply -Godot and -Ffmpeg if the executables aren't in their usual locations.
#>
param(
    [ValidateSet('compare', 'single', 'late', 'wildlife')][string]$Clip = 'compare',
    [switch]$Baseline,
    [string]$Godot = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Godot_v4.7.2-stable_win64.exe'),
    [string]$Ffmpeg = 'ffmpeg.exe'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$game = Join-Path $root 'game'
$name = if ($Clip -eq 'compare') { 'after' } else { $Clip }
if ($Baseline) {
    if ($Clip -ne 'compare') { throw 'Use -Baseline with compare.' }
    $name = 'before'
    $game = Join-Path $root 'captures\baseline\game'
    if (!(Test-Path -LiteralPath "$game\project.godot")) { throw "Missing baseline at $game" }
    Copy-Item -LiteralPath "$root\game\tools\record_clip.gd" -Destination "$game\tools\record_clip.gd"
}
$Godot = (Get-Command $Godot -CommandType Application).Source
$Ffmpeg = (Get-Command $Ffmpeg -CommandType Application).Source
$frames = Join-Path $root "captures\movie-$name-$(Get-Date -Format 'yyyyMMdd-HHmmss-fff')"
$appData = (New-Item -ItemType Directory -Path "$frames\appdata" -Force).FullName
$phase = if ($Clip -eq 'wildlife') { 'phase-6-ecosystem' } else { 'phase-2-5' }
$review = (New-Item -ItemType Directory -Path "$root\review\$phase" -Force).FullName
$count = @{ compare = 360; single = 180; late = 270; wildlife = 1260 }[$Clip]
$warmup = 30
$oldRoaming = $env:APPDATA
$oldLocal = $env:LOCALAPPDATA
try {
    $env:APPDATA = $appData
    $env:LOCALAPPDATA = $appData
    $options = @('--path', ('"{0}"' -f $game), '--fixed-fps', '30', '--quit-after', ($count + $warmup + 5))
    if ($Clip -eq 'wildlife') {
        $options += @('--audio-driver', 'Dummy', '--disable-vsync', '--script', 'res://tools/record_clip.gd', '--', $Clip, ('"{0}"' -f $frames))
        $warmup = 0 # The native viewport recorder skips its own warm-up.
    } else {
        $options += @('--resolution', '1152x648', '--write-movie', ('"{0}\frame.png"' -f $frames),
            '--script', 'res://tools/record_clip.gd', '--', $Clip)
    }
    $render = Start-Process -FilePath $Godot -WindowStyle Hidden -Wait -PassThru -ArgumentList $options -RedirectStandardOutput "$frames\render.log" -RedirectStandardError "$frames\errors.log"
} finally {
    $env:APPDATA = $oldRoaming
    $env:LOCALAPPDATA = $oldLocal
}
Get-Content -LiteralPath "$frames\render.log" | Select-String '^CLIP'
if ($render.ExitCode -ne 0 -or !(Select-String -LiteralPath "$frames\render.log" -Pattern '^CLIP complete' -Quiet) -or (Select-String -LiteralPath "$frames\errors.log" -Pattern 'ERROR:' -Quiet)) {
    Get-Content -LiteralPath "$frames\errors.log" | Select-Object -First 20
    throw "Godot failed. See $frames"
}
$images = @(Get-ChildItem -LiteralPath $frames -Filter 'frame*.png' | Sort-Object Name)
if ($images.Count -lt ($warmup + $count)) { throw "Missing frames in $frames" }
$digits = $images[0].BaseName.Substring('frame'.Length)
$pattern = "$frames\frame%0$($digits.Length)d.png"
$options = @('-y', '-loglevel', 'error', '-framerate', '30', '-start_number', ([int]$digits + $warmup),
    '-i', ('"{0}"' -f $pattern), '-frames:v', $count, '-an', '-c:v', 'libx264', '-crf', '14',
    '-pix_fmt', 'yuv420p', '-movflags', '+faststart')
if ($Clip -eq 'wildlife') { $options += @('-vf', 'scale=1920:1080:flags=neighbor') }
$options += ('"{0}\{1}.mp4"' -f $review, $name)
$encode = Start-Process -FilePath $Ffmpeg -WindowStyle Hidden -Wait -PassThru -ArgumentList $options -RedirectStandardError "$frames\encode.log"
if ($encode.ExitCode -ne 0) {
    Get-Content -LiteralPath "$frames\encode.log"
    throw 'FFmpeg could not encode the clip.'
}
Write-Output "$review\$name.mp4"
