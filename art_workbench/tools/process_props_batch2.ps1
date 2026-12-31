#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Audit,
    [switch]$Trial,
    [switch]$Search,
    [switch]$BuildNb3Bases,
    [switch]$IncludeDiffs,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Id,
    [switch]$PassThru
)
$ErrorActionPreference = 'Stop'

$root = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$core = Join-Path $PSScriptRoot 'PropTool.cs'
$ns = 'PropsB2_' + (Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
$type = "$ns.PropTool" -as [type]
if (!$type) {
    $source = Get-Content -Encoding UTF8 -Raw -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$source}"
    $type = "$ns.PropTool" -as [type]
}

$harborSheet = Join-Path $root '01_candidates\props\town_harbor_sheet_v01.png'
$interiorSheet = Join-Path $root '01_candidates\props\blacksmith_interior_sheet_v01.png'

# Name, Category, SourcePath, Quad(0=TL,1=TR,2=BL,3=BR), W, H, SpanH, BottomY, MaxW, FixedPitch, PhaseX, PhaseY, IsFoliage
$jobs = @(
    @('fountain_0',        'props',     $harborSheet,   0, 76, 68, 60, 62, 68, 0.0,  0.36,  0.36, $false),
    @('market_stall_0',    'buildings', $harborSheet,   1, 76, 60, 52, 54, 62, 0.0, -0.36, -0.18, $false),
    @('harbor_lamp',       'props',     $harborSheet,   2, 24, 56, 48, 52, 18, 0.0,  0.18,  0.00, $false),
    @('harbor_boat',       'props',     $harborSheet,   3, 76, 38, 30, 33, 68, 0.0, -0.18, -0.18, $false),
    @('red_furnace_lit_0', 'interiors', $interiorSheet, 0, 80, 74, 67, 70, 68, 0.0, -0.36,  0.36, $false),
    @('forge_anvil',       'interiors', $interiorSheet, 1, 44, 36, 30, 33, 36, 0.0, -0.18, -0.36, $false),
    @('weapon_rack',       'interiors', $interiorSheet, 2, 56, 48, 40, 42, 48, 0.0,  0.36,  0.36, $false),
    @('door_mat',          'interiors', $interiorSheet, 3, 44, 20, 17, 18, 38, 0.0, -0.36,  0.18, $false)
)

$destRoot = Join-Path $root '02_staged\sprites'
$previewDir = Join-Path $root 'previews'
if ($Trial) {
    $previewDir = Join-Path $previewDir 'props_b2_trial'
    $destRoot = Join-Path $previewDir 'sprites'
}
[void][IO.Directory]::CreateDirectory($previewDir)

$fountainNb3Base = Join-Path $root '01_candidates\props\town_nb3_fountain_base.png'
$forgeStallNb3Base = Join-Path $root '01_candidates\props\town_nb3_forge_stall_base.png'

if ($BuildNb3Bases) {
    $type::BuildNb3StripBase(
        [string[]]@($harborSheet, $harborSheet, $harborSheet, $harborSheet),
        [int[]]@(0, 0, 0, 0),
        2304, 1296, 960, $fountainNb3Base
    )
    Write-Output "NB3_FOUNTAIN_BASE_SAVED: $fountainNb3Base"

    $type::BuildNb3StripBase(
        [string[]]@($interiorSheet, $interiorSheet, $interiorSheet, $harborSheet),
        [int[]]@(0, 0, 0, 1),
        2304, 1296, 960, $forgeStallNb3Base
    )
    Write-Output "NB3_FORGE_STALL_BASE_SAVED: $forgeStallNb3Base"
}

$selected = if ($Id) { @($jobs | Where-Object { $_[0] -eq $Id }) } else { $jobs }
if ($selected.Count -eq 0) { throw "Unknown prop Id: $Id" }

$results = foreach ($j in $selected) {
    $name, $cat, $srcPath, $quad, $w, $h, $spanH, $botY, $maxW, $pitch, $px, $py, $foliage = $j
    $outPath = Join-Path $destRoot "$cat\$name.png"
    $tool = [Activator]::CreateInstance($type)
    $tool.Process($name, $cat, $srcPath, $quad, $outPath, $w, $h, $spanH, $botY, $maxW, $pitch, $px, $py, [bool]$foliage, [bool]$Search, [bool]$Audit)
    $tool
}

$fountainNb3Edit = Join-Path $root '01_candidates\props\town_nb3_fountain_v01_nb3.png'
$forgeStallNb3Edit = Join-Path $root '01_candidates\props\town_nb3_forge_stall_v01_nb3.png'
$diffResults = @()

if (!$Id) {
    $byName = @{}
    foreach ($r in $results) { $byName[$r.Name] = $r }

    if ($IncludeDiffs -or (Test-Path $fountainNb3Edit)) {
        if (Test-Path $fountainNb3Edit) {
            $fBase = $byName['fountain_0']
            $fDiffs = foreach ($col in @(1, 2, 3)) {
                $dName = "fountain_$col"
                $outPath = Join-Path $destRoot "props\$dName.png"
                $tool = [Activator]::CreateInstance($type)
                $tool.ProcessDiffEx($dName, $fBase, $fountainNb3Base, $fountainNb3Edit, $col, 4, 960, 12, $false, 22.0, $outPath, [bool]$Audit)
                $tool
            }
            $diffResults += $fDiffs
            $fRev = Join-Path $previewDir 'props_batch2_fountain_diffs_compare.png'
            $type::BuildBatch2DiffReviewSheet('喷泉 4 帧锁底水花循环复核（fountain_0 → 1 / 2 / 3 · 石池零漂移）', [object[]]@($fBase, $fBase, $fBase), [object[]]$fDiffs, $fRev)
            Write-Output "FOUNTAIN_DIFF_REVIEW_SAVED: $fRev"
        }
    }

    if ($IncludeDiffs -or (Test-Path $forgeStallNb3Edit)) {
        if (Test-Path $forgeStallNb3Edit) {
            $specs = @(
                @('red_furnace_lit_1', 'red_furnace_lit_0', 0, 12, $true,  20.0),
                @('red_furnace_lit_2', 'red_furnace_lit_0', 1, 12, $true,  20.0),
                @('red_furnace_dim',   'red_furnace_lit_0', 2, 12, $true,  20.0),
                @('market_stall_1',    'market_stall_0',    3, 10, $false, 22.0)
            )
            $bList = @()
            $fsDiffs = foreach ($sp in $specs) {
                $dName, $bName, $col, $lockRows, $lockA, $thresh = $sp
                $bp = $byName[$bName]
                $bList += $bp
                $outPath = Join-Path $destRoot "$($bp.Category)\$dName.png"
                $tool = [Activator]::CreateInstance($type)
                $tool.ProcessDiffEx($dName, $bp, $forgeStallNb3Base, $forgeStallNb3Edit, $col, 4, 960, $lockRows, [bool]$lockA, [double]$thresh, $outPath, [bool]$Audit)
                $tool
            }
            $diffResults += $fsDiffs
            $fsRev = Join-Path $previewDir 'props_batch2_forge_stall_diffs_compare.png'
            $type::BuildBatch2DiffReviewSheet('红炉 3 态 + 蓝白篷海产杂货摊锁底差分复核（石炉轮廓与木架零漂移）', [object[]]$bList, [object[]]$fsDiffs, $fsRev)
            Write-Output "FORGE_STALL_DIFF_REVIEW_SAVED: $fsRev"
        }
    }

    $reviewPath = Join-Path $previewDir 'props_batch2_compare.png'
    $reviewList = @($results) + @($diffResults | Where-Object { $_.Name -eq 'market_stall_1' })
    $type::BuildBatch2ReviewSheet($reviewList, $reviewPath)
    Write-Output "REVIEW_SAVED: $reviewPath"
}

$allResults = @($results) + @($diffResults)
$failed = @($allResults | Where-Object { !$_.Pass }).Count
if ($PassThru) {
    $allResults
} else {
    $allResults | Format-Table Name, Category, Size, Box, Bottom, TargetBottom, Semi, Dirty, Isolated, Components, InkErrors, Colors, BaseDrift, ChangedPx, Pass -AutoSize | Out-String -Width 240 | Write-Host
}
if ($failed -gt 0) { exit 1 }
exit 0
