# Draws the lists preview.exe saved as PNG, over a dusk gradient: render.ps1 -Lists a.txt,b.txt [-Crop x,y,w,h]
param([string[]]$Lists, [int[]]$Crop = @(0, 0, 640, 1080), [int]$W = 1920, [int]$H = 1080)
Add-Type -AssemblyName System.Drawing
$inv = [Globalization.CultureInfo]::InvariantCulture
$images = @{}
function ConvertTo-Color([string]$hex) {
    $v = [Convert]::ToUInt32($hex, 16)
    [Drawing.Color]::FromArgb([int]($v -band 255), [int](($v -shr 24) -band 255), [int](($v -shr 16) -band 255), [int](($v -shr 8) -band 255))
}
foreach ($list in $Lists) {
    $bmp = New-Object Drawing.Bitmap $W, $H
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $g.InterpolationMode = 'HighQualityBicubic'
    $bg = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.Rectangle 0, 0, $W, $H), ([Drawing.Color]::FromArgb(235, 130, 110)), ([Drawing.Color]::FromArgb(40, 60, 110)), 90
    $g.FillRectangle($bg, 0, 0, $W, $H)
    $fmt = [Drawing.StringFormat]::GenericTypographic.Clone()
    $fmt.FormatFlags = $fmt.FormatFlags -bor [Drawing.StringFormatFlags]::MeasureTrailingSpaces
    foreach ($line in [IO.File]::ReadAllLines($list, [Text.Encoding]::UTF8)) {
        $k = $line[0]
        if ($k -eq 'R') {
            $p = $line.Split(' ')
            $n = $p[1..4] | ForEach-Object { [double]::Parse($_, $inv) }
            $x0 = [math]::Round($n[0] * $W); $y0 = [math]::Round($n[1] * $H)
            $b = New-Object Drawing.SolidBrush (ConvertTo-Color $p[5])
            $g.FillRectangle($b, [int]$x0, [int]$y0, [int]([math]::Round(($n[0] + $n[2]) * $W) - $x0), [int]([math]::Round(($n[1] + $n[3]) * $H) - $y0))
            $b.Dispose()
        } elseif ($k -eq 'T') {
            $p = $line.Split(' ', 7)
            $n = $p[1..3] | ForEach-Object { [double]::Parse($_, $inv) }
            $f = New-Object Drawing.Font 'Segoe UI Semibold', ([single]($n[2] * $H)), ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
            $b = New-Object Drawing.SolidBrush (ConvertTo-Color $p[4])
            $tw = $g.MeasureString($p[6], $f, 9999, $fmt).Width
            $g.DrawString($p[6], $f, $b, [single]($n[0] * $W - $tw * [int]$p[5] / 2), [single]($n[1] * $H), $fmt)
            $f.Dispose(); $b.Dispose()
        } elseif ($k -eq 'I') {
            $p = $line.Split(' ', 7)
            $n = $p[1..5] | ForEach-Object { [double]::Parse($_, $inv) }
            if (-not $images[$p[6]]) { $images[$p[6]] = [Drawing.Image]::FromFile($p[6]) }
            $im = $images[$p[6]]
            $iw = $n[2] * $W; $ih = $n[3] * $H
            if ($ih -le 0) { $ih = $iw * $im.Height / $im.Width }
            $m = New-Object Drawing.Imaging.ColorMatrix; $m.Matrix33 = [single]$n[4]
            $ia = New-Object Drawing.Imaging.ImageAttributes; $ia.SetColorMatrix($m)
            $r = New-Object Drawing.Rectangle ([int][math]::Round($n[0] * $W)), ([int][math]::Round($n[1] * $H)), ([int][math]::Max(1, [math]::Round($iw))), ([int][math]::Max(1, [math]::Round($ih)))
            $g.DrawImage($im, $r, 0, 0, $im.Width, $im.Height, 'Pixel', $ia)
        }
    }
    $cut = $bmp.Clone((New-Object Drawing.Rectangle $Crop[0], $Crop[1], $Crop[2], $Crop[3]), $bmp.PixelFormat)
    $cut.Save([IO.Path]::ChangeExtension($list, '.png'), [Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose(); $cut.Dispose()
}
