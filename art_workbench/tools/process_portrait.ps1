#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Id,
    [string]$InputDir = "$PSScriptRoot\..\01_candidates\portraits",
    [string]$BaseImage,
    [hashtable]$Expressions = @{},
    [switch]$Single,
    [string]$OutDir = "$PSScriptRoot\..\02_staged\portraits",
    [string]$PreviewDir = "$PSScriptRoot\..\previews",
    [ValidateRange(0,40)][int]$TopMargin = 8,
    [ValidateRange(2,256)][int]$Colors = 72,
    [ValidateRange(1,120)][int]$BackgroundTolerance = 32,
    [ValidateRange(0,255)][int]$HighlightThreshold = 204,
    [switch]$NoHighlights,
    [ValidateRange(0,255)][int]$BandThreshold = 43,
    [ValidateRange(-1,1)][double]$PhaseOffsetX = 0,
    [ValidateRange(-1,1)][double]$PhaseOffsetY = 0,
    [hashtable]$ExpressionOffsets = @{},
    [switch]$PhaseSweep,
    [string]$SweepExpression,
    [int[]]$FaceCrop,
    [int[]]$FaceRegion,
    [switch]$PassThru
)
$ErrorActionPreference = 'Stop'
function Get-PortraitPath([string]$Path) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}
$validator = Join-Path $PSScriptRoot 'validate_preview.ps1'
$dest = Get-PortraitPath $OutDir
$preview = Get-PortraitPath $PreviewDir
if ($dest.TrimEnd('\') -eq $preview.TrimEnd('\')) { throw 'Use separate output and preview directories.' }
if ($Single -and $Expressions.Count) { throw 'Single conflicts with Expressions.' }
if (-not $BaseImage) {
    $matchesFound = @(Get-ChildItem -LiteralPath $InputDir -File -Filter "$Id*.png" |
        Where-Object { $_.BaseName -match "^$($Id)(_v[0-9]+)?$" })
    if ($matchesFound.Count -ne 1) { throw 'Expected one default PNG. Specify -BaseImage explicitly.' }
    $BaseImage = $matchesFound[0].FullName
    if (-not $Single -and -not $PSBoundParameters.ContainsKey('Expressions')) {
        $Expressions = @{}
        Get-ChildItem -LiteralPath $InputDir -File -Filter "$($Id)_*_nb3.png" | ForEach-Object {
            $expr = $_.BaseName.Substring($Id.Length + 1)
            $Expressions[$expr.Substring(0, $expr.Length - 4)] = $_.FullName
        }
    }
}
$names = @($Id)
$paths = @(Get-PortraitPath $BaseImage)
$px = @($PhaseOffsetX)
$py = @($PhaseOffsetY)
foreach ($key in $ExpressionOffsets.Keys) {
    if (-not $Expressions -or -not $Expressions.ContainsKey($key)) { throw "Unknown expression '$key'." }
}
foreach ($expr in ($Expressions.Keys | Sort-Object)) {
    if ($expr -notmatch '^[a-zA-Z0-9_-]+$') { throw "Invalid expression '$expr'." }
    $names += "$($Id)_$expr"
    $paths += Get-PortraitPath $Expressions[$expr]
    $offset = @(0,0)
    if ($ExpressionOffsets.ContainsKey($expr)) {
        $offset = [double[]]$ExpressionOffsets[$expr]
        if ($offset.Length -ne 2 -or [Math]::Abs($offset[0]) -gt 1 -or [Math]::Abs($offset[1]) -gt 1) {
            throw 'ExpressionOffsets values must be pairs of X,Y in [-1,1].'
        }
    }
    $px += $PhaseOffsetX + $offset[0]
    $py += $PhaseOffsetY + $offset[1]
}
foreach ($name in $names) {
    if ($paths -contains (Join-Path $dest "$name.png")) { throw 'Refusing to overwrite a source file.' }
}
$job = & $validator -LoadCore -OutputRoot $dest -PreviewDir $preview
$sweep = ''
if ($PhaseSweep) {
    [void][IO.Directory]::CreateDirectory($preview)
    $sweep = Join-Path $preview "$($Id)_phase_sweep"
}
if ($NoHighlights) { $HighlightThreshold = 0 }
$job.SweepExpression = $SweepExpression
$job.Load($names, $paths, $TopMargin, $BackgroundTolerance, $HighlightThreshold, $BandThreshold, $px, $py)
$job.Produce($dest, $Colors, $FaceRegion, $FaceCrop, $sweep)
& $validator -Id $Id -InputDir $dest -PreviewDir $preview -Context $job -FaceCrop $FaceCrop -FaceRegion $FaceRegion -PassThru:$PassThru
exit $LASTEXITCODE
