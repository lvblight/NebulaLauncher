$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$outputPath = Join-Path $root 'assets\NebulaIcon.ico'
$sizes = @(256, 128, 64, 48, 32, 16)
$images = New-Object 'System.Collections.Generic.List[byte[]]'

foreach ($size in $sizes) {
    $bitmap = [System.Drawing.Bitmap]::new($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $scale = $size / 256.0
    $graphics.ScaleTransform([single]$scale, [single]$scale)

    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $path.AddArc(12, 12, 232, 232, 180, 90); $path.AddArc(12, 12, 232, 232, 270, 90)
    $path.AddArc(12, 12, 232, 232, 0, 90); $path.AddArc(12, 12, 232, 232, 90, 90); $path.CloseFigure()
    $background = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.Rectangle]::new(0, 0, 256, 256), [System.Drawing.Color]::FromArgb(12, 8, 29), [System.Drawing.Color]::FromArgb(54, 25, 106), 52.0)
    $graphics.FillPath($background, $path)
    foreach ($star in @(@(39, 48, 3), @(206, 54, 4), @(217, 180, 3), @(46, 200, 3), @(78, 35, 2), @(178, 215, 2))) {
        $brush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(190, 211, 190, 255))
        $graphics.FillEllipse($brush, [single]$star[0], [single]$star[1], [single]$star[2], [single]$star[2]); $brush.Dispose()
    }
    $orbit = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(230, 182, 146, 255), 5)
    $graphics.DrawEllipse($orbit, 37, 83, 183, 91); $orbit.Dispose()
    $planet = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.Rectangle]::new(70, 56, 122, 144), [System.Drawing.Color]::FromArgb(196, 124, 255), [System.Drawing.Color]::FromArgb(76, 195, 255), 35.0)
    $graphics.FillEllipse($planet, 70, 56, 122, 144)
    $shadow = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(110, 22, 10, 52))
    $graphics.FillEllipse($shadow, 93, 64, 96, 132)
    $font = [System.Drawing.Font]::new('Segoe UI', 104, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $format = [System.Drawing.StringFormat]::new(); $format.Alignment = [System.Drawing.StringAlignment]::Center; $format.LineAlignment = [System.Drawing.StringAlignment]::Center
    $letter = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(252, 248, 255))
    $graphics.DrawString('N', $font, $letter, [System.Drawing.RectangleF]::new(74, 62, 115, 128), $format)

    $memory = [System.IO.MemoryStream]::new()
    $bitmap.Save($memory, [System.Drawing.Imaging.ImageFormat]::Png)
    $images.Add($memory.ToArray())
    $memory.Dispose(); $letter.Dispose(); $format.Dispose(); $font.Dispose(); $shadow.Dispose(); $planet.Dispose(); $background.Dispose(); $path.Dispose(); $graphics.Dispose(); $bitmap.Dispose()
}

$stream = [System.IO.File]::Open($outputPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
$writer = [System.IO.BinaryWriter]::new($stream)
$writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $dimension = if ($sizes[$i] -eq 256) { [byte]0 } else { [byte]$sizes[$i] }
    $writer.Write($dimension); $writer.Write($dimension); $writer.Write([byte]0); $writer.Write([byte]0)
    $writer.Write([uint16]1); $writer.Write([uint16]32); $writer.Write([uint32]$images[$i].Length); $writer.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($image in $images) { $writer.Write($image) }
$writer.Dispose(); $stream.Dispose()
Write-Output $outputPath
