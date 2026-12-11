param([string]$OutputPath=(Join-Path $PSScriptRoot '..\assets\dwarf-talk-launcher-v2.png'))
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
# Native 8x12 atlas: normal, hover, unread, unread hover; four columns each.
$bitmap=[Drawing.Bitmap]::new(128,36,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
$graphics=[Drawing.Graphics]::FromImage($bitmap)
$graphics.SmoothingMode=[Drawing.Drawing2D.SmoothingMode]::None
function Rect([int]$x,[int]$y,[int]$w,[int]$h,[string]$color) {
    $brush=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($color))
    try { $graphics.FillRectangle($brush,$x,$y,$w,$h) } finally { $brush.Dispose() }
}
try {
    $graphics.Clear([Drawing.Color]::Transparent)
    foreach($frame in 0,1,2,3) {
        $offset=$frame*32
        $hover=$frame%2 -eq 1
        $edge=if($hover){'#FFE49A'}else{'#C9A25A'}
        $inside=if($hover){'#282D38'}else{'#24212B'}
        $bubble=if($hover){'#4D9491'}else{'#356F73'}
        $outline=if($hover){'#FFF1C5'}else{'#E6D7AA'}
        Rect ($offset+1) 1 30 34 $inside
        Rect ($offset+1) 0 30 1 $edge
        Rect $offset 1 1 34 $edge
        Rect ($offset+31) 1 1 34 $edge
        Rect ($offset+1) 35 30 1 $edge
        Rect ($offset+2) 2 28 1 '#665139'
        Rect ($offset+2) 33 28 1 '#665139'
        Rect ($offset+2) 3 1 30 '#665139'
        Rect ($offset+29) 3 1 30 '#665139'
        # Pixel speech balloon and a short stepped tail.
        Rect ($offset+8) 8 17 1 $outline
        Rect ($offset+7) 9 1 12 $outline
        Rect ($offset+25) 9 1 12 $outline
        Rect ($offset+8) 21 17 1 $outline
        Rect ($offset+8) 9 17 12 $bubble
        Rect ($offset+10) 22 5 1 $outline
        Rect ($offset+10) 23 4 1 $outline
        Rect ($offset+10) 24 3 1 $outline
        Rect ($offset+10) 25 2 1 $outline
        Rect ($offset+10) 26 1 1 $outline
        Rect ($offset+11) 22 3 1 $bubble
        Rect ($offset+11) 23 2 1 $bubble
        Rect ($offset+11) 24 1 1 $bubble
        foreach($dot in 10,16,22) { Rect ($offset+$dot) 14 2 3 $outline }
        if($frame -ge 2) {
            # Quiet, steady unread dot; no flashing or notification popup.
            Rect ($offset+23) 2 6 1 '#171A20'
            Rect ($offset+22) 3 8 6 '#171A20'
            Rect ($offset+23) 9 6 1 '#171A20'
            Rect ($offset+24) 3 4 1 '#FFF1B0'
            Rect ($offset+23) 4 6 4 '#F2CF69'
            Rect ($offset+24) 8 4 1 '#C99D3E'
        }
    }
    $absolute=[IO.Path]::GetFullPath($OutputPath)
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($absolute)) | Out-Null
    $bitmap.Save($absolute,[Drawing.Imaging.ImageFormat]::Png)
    Get-Item -LiteralPath $absolute | Select-Object FullName,Length
} finally { $graphics.Dispose();$bitmap.Dispose() }
