param([string]$Ffmpeg = 'ffmpeg.exe')
# Join the real camera outputs at native scale. All type sits outside the picture.
$ErrorActionPreference = 'Stop'
$ff = (Get-Command $Ffmpeg -CommandType Application).Source
$root = Split-Path $PSScriptRoot -Parent
$review = Join-Path $root 'review\phase-2-5'
function New-ComparisonLabel([string]$Caption, [int]$Left, [int]$Top, [int]$Size, [string]$Color, [string]$When = '1') {
    "drawtext=fontfile=segoeuib.ttf:text='$Caption':x=$Left" + ":y=$Top" + ":fontsize=$Size" + ":fontcolor=$Color" + ":enable='$When'"
}
Push-Location (Join-Path $env:WINDIR 'Fonts')
try {
    $footer = @(
        '[0:v][1:v]hstack=inputs=2,pad=2304:738:0:0:0x0b242b',
        (New-ComparisonLabel 'ORIGINAL    /    CHERRY' 30 678 26 '0xffdc9a' 'gte(t,1)'),
        (New-ComparisonLabel 'UPDATED    /    OAK' 1182 678 26 '0xffdc9a' 'gte(t,1)'),
        (New-ComparisonLabel 'PRACTICE     /     ACCELERATED DATES' 620 681 21 '0xb2d9d1' 'gte(t,1)'),
        (New-ComparisonLabel 'DAY 58     /     IRISES' 1800 678 26 '0xe6f0dc' 'between(t,1,1.99)'),
        (New-ComparisonLabel 'DAY 59     /     SCOUT' 1800 678 26 '0xe6f0dc' 'between(t,2,6.99)'),
        (New-ComparisonLabel 'DAY 60     /     RESIDENT' 1800 678 26 '0xe6f0dc' 'gte(t,7)')
    ) -join ','
    & $ff -v error -y -i "$review\before.mp4" -i "$review\after.mp4" -filter_complex $footer -an -c:v libx264 -crf 14 -pix_fmt yuv420p -movflags +faststart "$review\Commit-Grove-Comparison.mp4"
    if ($LASTEXITCODE -ne 0) { throw 'Movie comparison failed' }

    $labels = @(
        '[0:v]pad=1152:704:0:56:0x0b242b[a];[1:v]pad=1152:704:0:56:0x0b242b[b];[a][b]vstack=inputs=2',
        (New-ComparisonLabel '01     /     ORIGINAL' 24 17 21 '0xffdc9a'),
        (New-ComparisonLabel '02     /     UPDATED' 24 721 21 '0xffdc9a'),
        (New-ComparisonLabel 'OAK     /     DAY 60' 950 18 18 '0xb2d9d1'),
        (New-ComparisonLabel 'OAK     /     DAY 60' 950 722 18 '0xb2d9d1')
    ) -join ','
    & $ff -v error -y -i "$root\captures\oakbase\window_day060_oak.png" -i "$root\captures\reviewed\window_day060_oak.png" -filter_complex $labels -frames:v 1 "$review\Commit-Grove-Oak.png"
    if ($LASTEXITCODE -ne 0) { throw 'Still comparison failed' }
} finally {
    Pop-Location
}
