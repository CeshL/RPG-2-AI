#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Audit,
    [switch]$Trial,
    [switch]$Search,
    [switch]$BuildNb3Base,
    [switch]$IncludeDiffs,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Id,
    [switch]$PassThru
)
$ErrorActionPreference = 'Stop'

$root = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$core = Join-Path $PSScriptRoot 'PropTool.cs'
$ns = 'PropsB3_' + (Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
$type = "$ns.PropTool" -as [type]
if (!$type) {
    $source = Get-Content -Encoding UTF8 -Raw -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$source}"
    $type = "$ns.PropTool" -as [type]
}

# Producer-approved E2 symmetry polish for vista_stele / vista_stele_lit (PhaseX = +0.50):
# - Aligns right pilaster inner groove x=31 -> x=30 (symmetric with left x=18, 2px pilasters on both sides)
# - Carves 1:1 symmetrical dormant compass rose & 4 vertical channels on x=19..29 (center x=24)
# - Synthesizes crisp E2 luminous star (circle + cardinal 4-pt + diagonal 4-pt + bright stone pockets)
#   and 4 symmetrical vertical rune lines with 0 drift outside rune & 0 base drift (y >= 47).
$steleRefineType = 'PropsB3_SteleE2Refiner' -as [type]
if (!$steleRefineType) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;

public static class PropsB3_SteleE2Refiner {
    static Color Hex(string h) {
        int v = Convert.ToInt32(h.TrimStart('#'), 16);
        return Color.FromArgb(255, (v >> 16) & 255, (v >> 8) & 255, v & 255);
    }

    public static void RefineDormantFile(string pngPath) {
        Bitmap src;
        using (var tmp = new Bitmap(pngPath)) src = new Bitmap(tmp);
        try {
            using (var b = new Bitmap(src)) {
                Color grooveDark = Hex("#6e6361");
                Color grooveMid  = Hex("#767373");
                Color grooveWarm = Hex("#7d6b62");
                Color grooveSoft = Hex("#8f867f");
                Color stoneMid   = Hex("#9d948c");
                Color stoneMidR  = Hex("#ada28f");
                Color stoneWarmL = Hex("#b7ab9a");
                Color stoneLitL  = Hex("#c9b9a2");

                // 1) Rebalance right pilaster (x=30 groove, x=31..32 2px pilaster) for y=22..46
                for (int y = 22; y <= 46; y++) {
                    Color old30 = src.GetPixel(30, y);
                    Color old31 = src.GetPixel(31, y);

                    int l31 = (3 * old31.R + 6 * old31.G + old31.B) / 10;
                    Color newGroove = (l31 <= 120) ? old31 : ((y % 2 == 0) ? grooveMid : grooveWarm);
                    if (y == 46) newGroove = grooveDark;
                    b.SetPixel(30, y, newGroove);

                    int l30 = (3 * old30.R + 6 * old30.G + old30.B) / 10;
                    Color newFace;
                    if (l30 >= 195) newFace = stoneWarmL;
                    else if (l30 >= 175) newFace = stoneMidR;
                    else if (l30 >= 130) newFace = stoneMid;
                    else newFace = grooveSoft;
                    b.SetPixel(31, y, newFace);
                }

                // 2) Symmetrical carved compass rose at (24, 27) inside x=19..29, y=22..32
                int cx = 24, cy = 27;
                for (int dy = -5; dy <= 5; dy++) {
                    for (int dx = -5; dx <= 5; dx++) {
                        int adx = Math.Abs(dx), ady = Math.Abs(dy);
                        if (adx == 5 && ady >= 2) continue;
                        if (ady == 5 && adx >= 2) continue;
                        int x = cx + dx, y = cy + dy;

                        bool isCenter    = (dx == 0 && dy == 0);
                        bool isCardInner = (dx == 0 && ady >= 1 && ady <= 3) || (dy == 0 && adx >= 1 && adx <= 3);
                        bool isCardOuter = (dx == 0 && ady >= 4 && ady <= 5) || (dy == 0 && adx >= 4 && adx <= 5);
                        bool isDiag      = (adx == 1 && ady == 1) || (adx == 2 && ady == 2);
                        bool isRing      = (adx == 1 && ady == 4) || (adx == 4 && ady == 1) ||
                                           (adx == 2 && ady == 3) || (adx == 3 && ady == 2);

                        if (isCenter) b.SetPixel(x, y, stoneLitL);
                        else if (isCardInner) b.SetPixel(x, y, (adx == 1 || ady == 1) ? grooveDark : grooveMid);
                        else if (isCardOuter) b.SetPixel(x, y, (adx == 4 || ady == 4) ? grooveMid : grooveSoft);
                        else if (isDiag) b.SetPixel(x, y, grooveSoft);
                        else if (isRing) b.SetPixel(x, y, grooveMid);
                        else if (adx <= 3 && ady <= 3) b.SetPixel(x, y, dx < 0 ? stoneWarmL : stoneMidR);
                        else b.SetPixel(x, y, stoneMid);
                    }
                }

                // 3) Symmetrical carved lower rune channels (x=19..29, y=33..46)
                for (int y = 33; y <= 46; y++) {
                    for (int x = 19; x <= 29; x++) {
                        Color baseTone;
                        if (y >= 44) {
                            baseTone = (x <= 24) ? stoneMid : ((y == 46) ? grooveSoft : stoneMid);
                        } else {
                            if (x < 23) baseTone = ((x + y) % 5 == 0) ? stoneMidR : stoneWarmL;
                            else if (x <= 26) baseTone = ((x + y) % 4 == 0) ? stoneWarmL : stoneMidR;
                            else baseTone = ((x + y) % 5 == 0) ? stoneMid : stoneMidR;
                        }
                        b.SetPixel(x, y, baseTone);
                    }
                }

                b.SetPixel(19, 33, grooveSoft); b.SetPixel(29, 33, grooveSoft);
                b.SetPixel(20, 34, grooveMid);  b.SetPixel(28, 34, grooveMid);
                b.SetPixel(19, 34, stoneMid);   b.SetPixel(29, 34, stoneMid);

                for (int y = 35; y <= 46; y++) {
                    Color gc = (y == 35) ? grooveMid : ((y <= 43) ? grooveMid : grooveDark);
                    if (y == 39) gc = grooveDark;
                    b.SetPixel(21, y, gc);
                    b.SetPixel(27, y, gc);
                }

                for (int y = 33; y <= 40; y++) {
                    Color gc = (y == 33 || y == 40) ? grooveSoft : grooveMid;
                    b.SetPixel(23, y, gc);
                    b.SetPixel(25, y, gc);
                }

                b.SetPixel(24, 34, grooveSoft);
                b.SetPixel(24, 36, grooveSoft);
                b.SetPixel(24, 38, grooveSoft);
                b.SetPixel(24, 40, grooveSoft);

                b.Save(pngPath, ImageFormat.Png);
            }
        } finally { src.Dispose(); }
    }

    public static void RefineLitFile(string dormantPath, string litPath) {
        using (var baseTmp = new Bitmap(dormantPath))
        using (var b = new Bitmap(baseTmp)) {
            int cx = 24, cy = 27;

            Color cCore     = Hex("#eefffd");
            Color cStarHi   = Hex("#dbfffd");
            Color cStarMid  = Hex("#99feff");
            Color cStarOut  = Hex("#88f1f7");
            Color cStarTip  = Hex("#61cbdd");
            Color cDiag1    = Hex("#99feff");
            Color cDiag2    = Hex("#88f1f7");
            Color cRingMain = Hex("#5ba0b7");
            Color cRingArc  = Hex("#5bb6cc");
            Color cPocket   = Hex("#becfc6");
            Color cOuterHlo = Hex("#c4c6b5");

            for (int dy = -5; dy <= 5; dy++) {
                for (int dx = -5; dx <= 5; dx++) {
                    int adx = Math.Abs(dx), ady = Math.Abs(dy);
                    int x = cx + dx, y = cy + dy;

                    if (dx == 0 && dy == 0) b.SetPixel(x, y, cCore);
                    else if ((dx == 0 && ady == 1) || (dy == 0 && adx == 1)) b.SetPixel(x, y, cStarHi);
                    else if ((dx == 0 && (ady == 2 || ady == 3)) || (dy == 0 && (adx == 2 || adx == 3))) b.SetPixel(x, y, cStarMid);
                    else if ((dx == 0 && ady == 4) || (dy == 0 && adx == 4)) b.SetPixel(x, y, cStarOut);
                    else if ((dx == 0 && ady == 5) || (dy == 0 && adx == 5)) b.SetPixel(x, y, cStarTip);
                    else if (adx == 1 && ady == 1) b.SetPixel(x, y, cDiag1);
                    else if (adx == 2 && ady == 2) b.SetPixel(x, y, cDiag2);
                    else if ((adx == 2 && ady == 3) || (adx == 3 && ady == 2)) b.SetPixel(x, y, cRingMain);
                    else if ((adx == 1 && ady == 4) || (adx == 4 && ady == 1)) b.SetPixel(x, y, cRingArc);
                    else if ((adx == 1 && (ady == 2 || ady == 3)) || (ady == 1 && (adx == 2 || adx == 3))) b.SetPixel(x, y, cPocket);
                    else if ((adx == 2 && ady == 4) || (adx == 4 && ady == 2)) b.SetPixel(x, y, cOuterHlo);
                }
            }

            Color cLineHi   = Hex("#88f1f7");
            Color cLineMid  = Hex("#75e3f2");
            Color cLineLow  = Hex("#61cbdd");
            Color cLineFade = Hex("#5bb6cc");
            Color cCenter   = Hex("#7eb4bf");
            Color cSoftEdge = Hex("#aabfbb");

            b.SetPixel(19, 33, cLineLow);  b.SetPixel(29, 33, cLineLow);
            b.SetPixel(20, 34, cLineMid);  b.SetPixel(28, 34, cLineMid);
            b.SetPixel(19, 34, cSoftEdge); b.SetPixel(29, 34, cSoftEdge);

            for (int y = 33; y <= 40; y++) {
                Color lc = (y == 33) ? cLineLow : ((y <= 38) ? cLineHi : ((y == 39) ? cLineMid : cLineLow));
                b.SetPixel(23, y, lc);
                b.SetPixel(25, y, lc);
            }
            b.SetPixel(24, 34, cCenter);
            b.SetPixel(24, 36, cCenter);
            b.SetPixel(24, 38, cCenter);
            b.SetPixel(24, 40, cLineLow);

            for (int y = 35; y <= 46; y++) {
                Color lc = (y <= 40) ? cLineHi : ((y <= 43) ? cLineMid : ((y <= 45) ? cLineLow : cLineFade));
                b.SetPixel(21, y, lc);
                b.SetPixel(27, y, lc);
                if (y <= 42) {
                    b.SetPixel(20, y, cSoftEdge);
                    b.SetPixel(28, y, cSoftEdge);
                }
            }
            b.Save(litPath, ImageFormat.Png);
        }
    }
}
'@
    $steleRefineType = 'PropsB3_SteleE2Refiner' -as [type]
}

function Sync-PropToolStaged($propTool, [string]$pngPath, $baseTool, [int]$lockRowsFromBottom) {
    $flags = [System.Reflection.BindingFlags]'NonPublic,Instance'
    $pxType = "$ns.PropTool+Pixels" -as [type]
    $newStaged = [Activator]::CreateInstance($pxType, @($pngPath))
    $type.GetField('staged', $flags).SetValue($propTool, $newStaged)
    [void]$type.GetMethod('Validate', $flags).Invoke($propTool, @($pngPath))
    if ($null -ne $baseTool) {
        $baseStaged = $type.GetField('staged', $flags).GetValue($baseTool)
        $w = $newStaged.W; $h = $newStaged.H
        $hardLockY = $propTool.TargetBottom - $lockRowsFromBottom + 1
        $drift = 0; $changed = 0
        for ($y = 0; $y -lt $h; $y++) {
            for ($x = 0; $x -lt $w; $x++) {
                if ($newStaged.Data[$y * $w + $x] -ne $baseStaged.Data[$y * $w + $x]) {
                    $changed++
                    if ($y -ge $hardLockY) { $drift++ }
                }
            }
        }
        $propTool.BaseDrift = $drift
        $propTool.ChangedPx = $changed
        $propTool.Pass = $propTool.Pass -and ($drift -eq 0) -and ($changed -gt 0)
    }
}

$wildSheet = Join-Path $root '01_candidates\props\wild_landmarks_sheet_v01.png'
$steleSrc  = Join-Path $root '01_candidates\props\Pixel_art_wind_spirit_monument_072973b4.png'
$daisSrc   = Join-Path $root '01_candidates\props\ancient_altar_dais_v01.png'

# Name, Category, SourcePath, Quad(0=TL,1=TR,2=BL,3=BR,-1=Full), W, H, SpanH, BottomY, MaxW, FixedPitch, PhaseX, PhaseY, IsFoliage
$jobs = @(
    @('vista_stele',                'props', $steleSrc,  -1,  48, 64, 54, 58, 36, 0.0,  0.50,  0.00, $false),
    @('crystal_switch_off',         'props', $wildSheet,  1,  36, 48, 38, 44, 28, 0.0, -0.36, -0.18, $false),
    @('altar_totem_dormant',        'props', $wildSheet,  2,  48, 64, 54, 58, 38, 0.0, -0.36, -0.36, $false),
    @('signpost_right',             'props', $wildSheet,  3,  36, 44, 36, 40, 28, 0.0,  0.36, -0.18, $false),
    @('ancient_altar_dais_dormant', 'props', $daisSrc,   -1, 128, 96, 66, 79, 122, 0.0, -0.18,  0.00, $false)
)

$destRoot = Join-Path $root '02_staged\sprites'
$previewDir = Join-Path $root 'previews'
if ($Trial) {
    $previewDir = Join-Path $previewDir 'props_b3_trial'
    $destRoot = Join-Path $previewDir 'sprites'
}
[void][IO.Directory]::CreateDirectory($previewDir)

$wildNb3Base = Join-Path $root '01_candidates\props\wild_nb3_glow_base.png'
if ($BuildNb3Base) {
    $type::BuildNb3StripBase(
        [string[]]@($steleSrc, $wildSheet, $wildSheet, $daisSrc),
        [int[]]@(-1, 1, 2, -1),
        2304, 1296, 960, $wildNb3Base
    )
    Write-Output "NB3_WILD_BASE_SAVED: $wildNb3Base"
}

$selected = if ($Id) { @($jobs | Where-Object { $_[0] -eq $Id }) } else { $jobs }
if ($selected.Count -eq 0) { throw "Unknown prop Id: $Id" }

$results = foreach ($j in $selected) {
    $name, $cat, $srcPath, $quad, $w, $h, $spanH, $botY, $maxW, $pitch, $px, $py, $foliage = $j
    $outPath = Join-Path $destRoot "$cat\$name.png"
    $tool = [Activator]::CreateInstance($type)
    $doSearch = [bool]$Search -and ($Id -or $name -eq 'vista_stele')
    $tool.Process($name, $cat, $srcPath, $quad, $outPath, $w, $h, $spanH, $botY, $maxW, $pitch, $px, $py, [bool]$foliage, $doSearch, [bool]$Audit)
    if ($name -eq 'vista_stele' -and !$Audit) {
        $steleRefineType::RefineDormantFile($outPath)
        Sync-PropToolStaged $tool $outPath $null 0
    }
    $tool
}

$mirrorList = @()
if (!$Id -or $Id -eq 'signpost_right') {
    $spRight = $results | Where-Object { $_.Name -eq 'signpost_right' } | Select-Object -First 1
    if ($spRight) {
        $mTool = [Activator]::CreateInstance($type)
        $mOut = Join-Path $destRoot "props\signpost_left.png"
        $mTool.MirrorFrom('signpost_left', $spRight, $mOut, [bool]$Audit)
        $mirrorList += $mTool
    }
}

$wildNb3Edit = Join-Path $root '01_candidates\props\Edit_wild_relics_rune_images_888a907f.png'
$steleLitEdit = (Get-ChildItem -Path (Join-Path $root '01_candidates\props') -Filter '*_08ea1f9c.png' -File | Select-Object -First 1 -ExpandProperty FullName)
if (!$steleLitEdit) { $steleLitEdit = Join-Path $root '01_candidates\props\vista_stele_lit_v02_nb3.png' }
$diffResults = @()
if (!$Id -and ($IncludeDiffs -or (Test-Path $wildNb3Edit) -or (Test-Path $steleLitEdit))) {
    $byName = @{}
    foreach ($r in $results) { $byName[$r.Name] = $r }
    $bList = @()

    if (Test-Path $steleLitEdit) {
        $bp = $byName['vista_stele']
        $bList += $bp
        $dormPath = Join-Path $destRoot "props\vista_stele.png"
        $outPath = Join-Path $destRoot "props\vista_stele_lit.png"
        $tool = [Activator]::CreateInstance($type)
        $tool.ProcessDiffEx('vista_stele_lit', $bp, $steleSrc, $steleLitEdit, 0, 1, 0, 12, $true, 18.0, $outPath, [bool]$Audit)
        if (!$Audit) {
            $steleRefineType::RefineLitFile($dormPath, $outPath)
            Sync-PropToolStaged $tool $outPath $bp 12
        }
        $diffResults += $tool
    }

    if (Test-Path $wildNb3Edit) {
        # DiffName, BaseName, Col, LockRowsFromBottom, LockOuterAlpha, RgbThresh
        $specs = @(
            @('crystal_switch_on',           'crystal_switch_off',         1, 10, $true,  18.0),
            @('altar_totem_purified',        'altar_totem_dormant',        2, 12, $true,  18.0),
            @('ancient_altar_dais_purified', 'ancient_altar_dais_dormant', 3, 10, $true,  18.0)
        )
        foreach ($sp in $specs) {
            $dName, $bName, $col, $lockRows, $lockA, $thresh = $sp
            $bp = $byName[$bName]
            $bList += $bp
            $outPath = Join-Path $destRoot "props\$dName.png"
            $tool = [Activator]::CreateInstance($type)
            $tool.ProcessDiffEx($dName, $bp, $wildNb3Base, $wildNb3Edit, $col, 4, 960, $lockRows, [bool]$lockA, [double]$thresh, $outPath, [bool]$Audit)
            $diffResults += $tool
        }
    }

    if ($diffResults.Count -gt 0) {
        $revDiff = Join-Path $previewDir 'props_batch3_diffs_compare.png'
        $type::BuildBatch2DiffReviewSheet('野外地标点亮与古林祭坛净化锁底复核（0 漂移）', [object[]]$bList, [object[]]$diffResults, $revDiff)
        Write-Output "WILD_DIFF_REVIEW_SAVED: $revDiff"
    }
}

if (!$Id) {
    $reviewPath = Join-Path $previewDir 'props_batch3_compare.png'
    $reviewJobs = @($results) + @($mirrorList)
    $type::BuildBatch3ReviewSheet([object[]]$reviewJobs, $reviewPath)
    Write-Output "REVIEW_SAVED: $reviewPath"
}

$allResults = @($results) + @($mirrorList) + @($diffResults)
$failed = @($allResults | Where-Object { !$_.Pass }).Count
if ($PassThru) {
    $allResults
} else {
    $allResults | Format-Table Name, Category, Size, Box, Bottom, TargetBottom, Semi, Dirty, Isolated, Components, InkErrors, Colors, BaseDrift, ChangedPx, Pass -AutoSize | Out-String -Width 240 | Write-Host
}
if ($failed -gt 0) { exit 1 }
exit 0
