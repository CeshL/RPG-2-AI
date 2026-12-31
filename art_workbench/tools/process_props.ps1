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
$ns = 'Props_' + (Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
$type = "$ns.PropTool" -as [type]
if (!$type) {
    $source = Get-Content -Encoding UTF8 -Raw -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$source}"
    $type = "$ns.PropTool" -as [type]
}

$craftSheet = Join-Path $root '01_candidates\props\props_craft_sheet_v01.png'
$natureSheet = Join-Path $root '01_candidates\props\props_nature_sheet_v01.png'

# Name, Category, SourcePath, Quad(0=TL,1=TR,2=BL,3=BR,-1=Full), W, H, SpanH, BottomY, MaxW, FixedPitch, PhaseX, PhaseY, IsFoliage
# Chests use 36x48 (Bottom=37 -> world_y = 37 - 24 - 13 = 0, identical to 36x32 y=29)
# so NB3 opened lids preserve 2px top margin with zero shrinking and zero Godot code changes.
$jobs = @(
    @('bench',               'props',  $craftSheet,  0, 48, 28, 25, 25, 38, 0.0,  -0.18, -0.36, $false),
    @('training_dummy',      'props',  $craftSheet,  1, 48, 52, 44, 46, 30, 0.0,   0.36,  0.00, $false),
    @('chest_common_closed', 'props',  $craftSheet,  2, 36, 48, 23, 37, 28, 13.8,  0.18, -0.36, $false),
    @('chest_rare_closed',   'props',  $craftSheet,  3, 36, 48, 23, 37, 28, 13.8,  0.18, -0.36, $false),
    @('cliff_rock',          'nature', $natureSheet, 0, 36, 28, 22, 26, 32, 0.0,  -0.18, -0.36, $false),
    @('ore_vein',            'props',  $natureSheet, 1, 42, 40, 35, 38, 36, 0.0,  -0.18, -0.36, $false),
    @('bush_full',           'props',  $natureSheet, 2, 32, 32, 22, 27, 28, 16.5,  0.00, -0.18, $true),
    @('bush_cut',            'props',  $natureSheet, 3, 32, 32, 11, 27, 22, 13.2,  0.00,  0.00, $true)
)

$destRoot = Join-Path $root '02_staged\sprites'
$previewDir = Join-Path $root 'previews'
if ($Trial) {
    $previewDir = Join-Path $previewDir 'props_trial'
    $destRoot = Join-Path $previewDir 'sprites'
}
[void][IO.Directory]::CreateDirectory($previewDir)

if ($BuildNb3Base) {
    $nb3Base = Join-Path $root '01_candidates\props\props_nb3_diff_base.png'
    $type::BuildNb3DiffBase($craftSheet, $natureSheet, $nb3Base)
    Write-Output "NB3_BASE_SAVED: $nb3Base"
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

$nb3BasePath = Join-Path $root '01_candidates\props\props_nb3_diff_base.png'
$nb3EditPath = Join-Path $root '01_candidates\props\props_nb3_diff_v01_nb3.png'
$diffResults = @()
if (!$Id -and ($IncludeDiffs -or (Test-Path $nb3EditPath))) {
    $byName = @{}
    foreach ($r in $results) { $byName[$r.Name] = $r }
    # DiffName, BaseName, ColIndex, HardLockRowsFromBottom
    $diffSpecs = @(
        @('chest_common_open', 'chest_common_closed', 0, 6),
        @('chest_rare_open',   'chest_rare_closed',   1, 6),
        @('ore_vein_depleted', 'ore_vein',            2, 10)
    )
    $baseList = @()
    $diffResults = foreach ($ds in $diffSpecs) {
        $dName, $bName, $colIdx, $lockRows = $ds
        $bp = $byName[$bName]
        $baseList += $bp
        $outPath = Join-Path $destRoot "$($bp.Category)\$dName.png"
        $tool = [Activator]::CreateInstance($type)
        $tool.ProcessDiff($dName, $bp, $nb3BasePath, $nb3EditPath, $colIdx, $lockRows, $outPath, [bool]$Audit)
        $tool
    }
    $diffReviewPath = Join-Path $previewDir 'props_batch1_diffs_compare.png'
    $type::BuildDiffReviewSheet([object[]]$baseList, [object[]]$diffResults, $diffReviewPath)
    Write-Output "DIFF_REVIEW_SAVED: $diffReviewPath"
}

if (!$Id) {
    $reviewPath = Join-Path $previewDir 'props_batch1_compare.png'
    $type::BuildReviewSheet($results, $reviewPath)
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
