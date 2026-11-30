Add-Type -AssemblyName System.Drawing

$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

# Background
$bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 10, 12, 16))
$g.FillRectangle($bg, 0, 0, $size, $size)

# Soft radial glow behind the button
for ($i = 40; $i -ge 1; $i--) {
    $r = 320 + ($i * 3)
    $a = [int](9 * (1 - ($i / 40.0)))
    $glow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb($a, 255, 176, 32))
    $g.FillEllipse($glow, (512 - $r), (512 - $r), ($r * 2), ($r * 2))
    $glow.Dispose()
}

# Amber push-to-talk button
$amber = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 176, 32))
$g.FillEllipse($amber, (512 - 330), (512 - 330), 660, 660)

# Inner highlight ring
$ringPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 255, 255, 255), 6)
$g.DrawEllipse($ringPen, (512 - 310), (512 - 310), 620, 620)
$ringPen.Dispose()

# Microphone body (dark capsule on amber)
$dark = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 12, 14, 18))
$bodyPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$x = 455.0
$y = 330.0
$w = 114.0
$h = 210.0
$radius = 55.0
$bodyPath.AddArc($x, $y, ($radius * 2), ($radius * 2), 180, 90)
$bodyPath.AddArc(($x + $w - $radius * 2), $y, ($radius * 2), ($radius * 2), 270, 90)
$bodyPath.AddArc(($x + $w - $radius * 2), ($y + $h - $radius * 2), ($radius * 2), ($radius * 2), 0, 90)
$bodyPath.AddArc($x, ($y + $h - $radius * 2), ($radius * 2), ($radius * 2), 90, 90)
$bodyPath.CloseFigure()
$g.FillPath($dark, $bodyPath)

# Cradle
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 12, 14, 18), 26)
$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($pen, 400, 430, 224, 200, 0, 180)

# Stem + base
$g.DrawLine($pen, 512, 630, 512, 668)
$g.DrawLine($pen, 462, 668, 562, 668)
$pen.Dispose()

# Radio waves, upper right
$waveColor = [System.Drawing.Color]::FromArgb(235, 255, 176, 32)
foreach ($r in 368, 416, 464) {
    $wavePen = New-Object System.Drawing.Pen($waveColor, 15)
    $wavePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $wavePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawArc($wavePen, (512 - $r), (512 - $r), ($r * 2), ($r * 2), -58, 52)
    $wavePen.Dispose()
}

$g.Dispose()

$out = Join-Path $PSScriptRoot '..\Intercom\Assets.xcassets\AppIcon.appiconset\AppIcon.png'
$out = [System.IO.Path]::GetFullPath($out)
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()

$check = [System.Drawing.Image]::FromFile($out)
"$out -> $($check.Width)x$($check.Height), $([math]::Round((Get-Item $out).Length / 1KB, 1)) KB"
$check.Dispose()
