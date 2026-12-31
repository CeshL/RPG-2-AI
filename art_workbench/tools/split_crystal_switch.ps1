#requires -Version 5.1
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$srcOff = Join-Path $root '02_staged\sprites\props\crystal_switch_off.png'
$srcOn  = Join-Path $root '02_staged\sprites\props\crystal_switch_on.png'
$outDir = Join-Path $root '02_staged\sprites\props'
$prevDir = Join-Path $root 'previews'

$bOff = [System.Drawing.Bitmap]::new($srcOff)
$bOn  = [System.Drawing.Bitmap]::new($srcOn)
$W = $bOff.Width; $H = $bOff.Height
$ink = [System.Drawing.Color]::FromArgb(255, 0x23, 0x1c, 0x24)
$inkArgb = $ink.ToArgb()

function IsGemCore([int]$x, [int]$y) {
    if ($y -le 26) { return $true }
    if ($y -eq 27) { return ($x -ge 15 -and $x -le 21) }
    if ($y -eq 28) { return ($x -ge 16 -and $x -le 20) }
    if ($y -eq 29) { return ($x -ge 16 -and $x -le 20) }
    if ($y -eq 30) { return ($x -ge 17 -and $x -le 19) }
    if ($y -eq 31) { return ($x -eq 18) }
    return $false
}

function WrapInk([System.Drawing.Bitmap]$core) {
    $out = [System.Drawing.Bitmap]::new($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $c = $core.GetPixel($x, $y)
            if ($c.A -ge 128) { $out.SetPixel($x, $y, $c) }
        }
    }
    $dx = @(-1, 1, 0, 0)
    $dy = @(0, 0, -1, 1)
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            if ($core.GetPixel($x, $y).A -lt 128) { continue }
            for ($k = 0; $k -lt 4; $k++) {
                $nx = $x + $dx[$k]; $ny = $y + $dy[$k]
                if ($nx -ge 0 -and $nx -lt $W -and $ny -ge 0 -and $ny -lt $H) {
                    if ($core.GetPixel($nx, $ny).A -lt 128) {
                        $out.SetPixel($nx, $ny, $ink)
                    }
                }
            }
        }
    }
    return $out
}

function BuildGem([System.Drawing.Bitmap]$src) {
    $core = [System.Drawing.Bitmap]::new($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $c = $src.GetPixel($x, $y)
            if ($c.A -lt 128 -or $c.ToArgb() -eq $inkArgb) { continue }
            if (IsGemCore $x $y) {
                $core.SetPixel($x, $y, $c)
            }
        }
    }
    $wrapped = WrapInk $core
    $core.Dispose()
    return $wrapped
}

function BuildPedestal([System.Drawing.Bitmap]$src) {
    $core = [System.Drawing.Bitmap]::new($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    # 1. Keep all non-gem core pixels in pedestal region (y >= 27)
    for ($y = 27; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $c = $src.GetPixel($x, $y)
            if ($c.A -lt 128 -or $c.ToArgb() -eq $inkArgb) { continue }
            if (!(IsGemCore $x $y)) {
                $core.SetPixel($x, $y, $c)
            }
        }
    }
    # 2. Fill the carved recessed stone socket cradle smoothly using pedestal's own stone shades
    $recessDeep = [System.Drawing.Color]::FromArgb(255, 0x43, 0x41, 0x56)
    $recessMid  = [System.Drawing.Color]::FromArgb(255, 0x63, 0x5B, 0x6B)
    $recessRim  = [System.Drawing.Color]::FromArgb(255, 0x9A, 0x86, 0x84)
    $rimHi      = [System.Drawing.Color]::FromArgb(255, 0xD0, 0xB3, 0xA0)
    # Back rim of stone cradle (y=28: x=15..21)
    for ($x = 15; $x -le 21; $x++) {
        if ($core.GetPixel($x, 28).A -lt 128) {
            $core.SetPixel($x, 28, $(if ($x -eq 15 -or $x -eq 21) { $rimHi } else { $recessRim }))
        }
    }
    # Recessed bowl interior (y=29..30: x=15..21)
    for ($y = 29; $y -le 30; $y++) {
        for ($x = 15; $x -le 21; $x++) {
            if ($core.GetPixel($x, $y).A -lt 128) {
                $col = if ($y -eq 29 -and $x -ge 17 -and $x -le 19) { $recessDeep } else { $recessMid }
                $core.SetPixel($x, $y, $col)
            }
        }
    }
    # Bottom of cradle just above front rim (y=31: x=17..19)
    for ($x = 17; $x -le 19; $x++) {
        $core.SetPixel($x, 31, $recessMid)
    }
    $wrapped = WrapInk $core
    $core.Dispose()
    return $wrapped
}

$ped   = BuildPedestal $bOff
$gemOf = BuildGem $bOff
$gemOn = BuildGem $bOn

$pPed   = Join-Path $outDir 'crystal_switch_pedestal.png'
$pGemOf = Join-Path $outDir 'crystal_switch_gem_off.png'
$pGemOn = Join-Path $outDir 'crystal_switch_gem_on.png'
$ped.Save($pPed, [System.Drawing.Imaging.ImageFormat]::Png)
$gemOf.Save($pGemOf, [System.Drawing.Imaging.ImageFormat]::Png)
$gemOn.Save($pGemOn, [System.Drawing.Imaging.ImageFormat]::Png)

# Quick validation
foreach ($item in @(@('pedestal',$ped), @('gem_off',$gemOf), @('gem_on',$gemOn))) {
    $nm, $bmp = $item
    $semi = 0; $dirty = 0; $solid = 0; $minY = $H; $maxY = -1
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $c = $bmp.GetPixel($x, $y)
            if ($c.A -gt 0 -and $c.A -lt 255) { $semi++ }
            if ($c.A -eq 0 -and $c.ToArgb() -ne 0) { $dirty++ }
            if ($c.A -ge 128) { $solid++; if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y } }
        }
    }
    Write-Output ("SPLIT_OK: {0,-10} {1}x{2} y={3}..{4} solid={5} semi={6} dirty={7}" -f $nm, $bmp.Width, $bmp.Height, $minY, $maxY, $solid, $semi, $dirty)
}

# Build crisp preview sheet (6x individual layers + 3x hover states on dirt road)
$pw = 960; $ph = 440
$prev = [System.Drawing.Bitmap]::new($pw, $ph, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($prev)
$g.Clear([System.Drawing.Color]::FromArgb(255, 0x18, 0x23, 0x32))
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half

$fontT = [System.Drawing.Font]::new("Microsoft YaHei UI", 16, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$fontS = [System.Drawing.Font]::new("Microsoft YaHei UI", 12, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$brW = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 0xf4, 0xef, 0xe3))
$brM = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 0x72, 0xea, 0xd1))
$brC = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 0x23, 0x31, 0x42))
$brDirt = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 0xca, 0xa7, 0x7c))
$brSh = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(95, 28, 34, 46))

$g.DrawString("共鸣水晶机关无损双层拆分复核（石底座钉地不动 + 菱形水晶独立悬空缓浮）", $fontT, $brW, 16, 12)

function DrawChecker([System.Drawing.Graphics]$gg, [int]$x0, [int]$y0, [int]$cw, [int]$ch) {
    $b1 = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 0xbc, 0xc4, 0xc6))
    $b2 = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 0xa6, 0xb0, 0xb5))
    $gg.FillRectangle($b1, $x0, $y0, $cw, $ch)
    for ($yy = 0; $yy -lt $ch; $yy += 10) {
        for ($xx = (($yy / 10) % 2) * 10; $xx -lt $cw; $xx += 20) {
            $gg.FillRectangle($b2, $x0 + $xx, $y0 + $yy, [Math]::Min(10, $cw - $xx), [Math]::Min(10, $ch - $yy))
        }
    }
    $b1.Dispose(); $b2.Dispose()
}

$cards = @(
    @('静止石底座 4x', $ped,   16),
    @('悬浮水晶(关) 4x', $gemOf, 188),
    @('悬浮水晶(开) 4x', $gemOn, 360)
)
foreach ($cd in $cards) {
    $lbl, $im, $cx = $cd
    $g.FillRectangle($brC, $cx, 46, 160, 232)
    $g.DrawString($lbl, $fontS, $brM, $cx + 10, 52)
    DrawChecker $g ($cx + 8) 74 144 192
    $g.DrawImage($im, $cx + 8, 74, $W * 4, $H * 4)
}

# Right panel: 4x hover height simulation on dirt road (Low -1px, Mid -2.5px, High -4px)
$g.FillRectangle($brC, 536, 46, 408, 376)
$g.DrawString("实机泥土路 4x 悬空动画位置模拟（石座与影不动，仅水晶浮动）", $fontS, $brM, 548, 52)
$g.FillRectangle($brDirt, 548, 76, 384, 334)

$states = @(
    @('关 · 低点 (-1px)', $gemOf, -1, 560, 96),
    @('关 · 高点 (-4px)', $gemOf, -4, 748, 96),
    @('开 · 低点 (-1px)', $gemOn, -1, 560, 250),
    @('开 · 高点 (-4px)', $gemOn, -4, 748, 250)
)
foreach ($st in $states) {
    $lbl, $gem, $dy, $sx, $sy = $st
    # Snug contact shadow under stone pedestal (bottom y=44 -> sy + 44*4)
    $g.FillRectangle($brSh, $sx + 16, $sy + 42 * 4, 24 * 4, 6 * 4)
    $g.DrawImage($ped, $sx, $sy, $W * 4, $H * 4)
    $g.DrawImage($gem, $sx, $sy + $dy * 4, $W * 4, $H * 4)
    $g.DrawString($lbl, $fontS, [System.Drawing.Brushes]::Black, $sx + 18, $sy + 148)
}

# Bottom-left info box
$g.FillRectangle($brC, 16, 290, 504, 132)
$g.DrawString("拆分要点：", $fontS, $brM, 28, 302)
$g.DrawString("1. 静止石座 (crystal_switch_pedestal.png) 钉死地面 + 24x6 接触矩形影", $fontS, $brW, 28, 326)
$g.DrawString("2. 悬浮水晶 (crystal_switch_gem_{off,on}.png) 在石槽上方 -1px..-4px 缓浮", $fontS, $brW, 28, 350)
$g.DrawString("3. 弓箭命中瞬间仅水晶本体触发弹性回弹与青光呼吸，石座稳如泰山", $fontS, $brW, 28, 374)

$prevPath = Join-Path $prevDir 'crystal_switch_split_preview.png'
$prev.Save($prevPath, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "SPLIT_PREVIEW_SAVED: $prevPath"

$g.Dispose(); $prev.Dispose()
$ped.Dispose(); $gemOf.Dispose(); $gemOn.Dispose()
$bOff.Dispose(); $bOn.Dispose()
