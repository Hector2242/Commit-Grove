# Preserve the old entry point and keep all new recordings out of the Phase 2 archive.
param(
    [string]$Godot = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Godot_v4.7.2-stable_win64.exe'),
    [string]$Ffmpeg = 'ffmpeg.exe'
)
& (Join-Path $PSScriptRoot 'record_clip.ps1') compare -Godot $Godot -Ffmpeg $Ffmpeg
