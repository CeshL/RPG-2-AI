#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory, ParameterSetName='Audit')]
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Id,
    [string]$InputDir = "$PSScriptRoot\..\02_staged\portraits",
    [string]$PreviewDir = "$PSScriptRoot\..\previews",
    [string]$BaseImage,
    [hashtable]$Expressions = @{},
    [string[]]$ExpressionNames,
    [int[]]$FaceCrop,
    [int[]]$FaceRegion,
    [ValidateRange(0,40)][int]$TopMargin = 8,
    [ValidateRange(1,120)][int]$BackgroundTolerance = 32,
    [switch]$PassThru,
    [Parameter(Mandatory, ParameterSetName='Loader')][switch]$LoadCore,
    [object]$Context,
    [string]$OutputRoot
)
$ErrorActionPreference = 'Stop'

function Assert-PortraitDirectory([string]$Directory, [bool]$IsPreview) {
    $blocked = @("$PSScriptRoot\..\..\assets", "$PSScriptRoot\..\01_candidates")
    if ($IsPreview) { $blocked += "$PSScriptRoot\..\02_staged" }
    $target = [IO.Path]::GetFullPath($Directory).TrimEnd('\') + '\'
    foreach ($folder in $blocked) {
        if ($target.StartsWith([IO.Path]::GetFullPath($folder) + '\', [StringComparison]::OrdinalIgnoreCase)) {
            throw "Protected directory: $target"
        }
    }
}
if ($OutputRoot) { Assert-PortraitDirectory $OutputRoot $false }
Assert-PortraitDirectory ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PreviewDir)) $true

# Compile once per source revision. No persistent binary and no stale type after edits.
if ($LoadCore) {
    $core = Join-Path $PSScriptRoot 'PortraitTool.cs'
    $ns = 'Portrait_' + (Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
    $type = "$ns.PortraitTool" -as [type]
    if (-not $type) {
        $source = Get-Content -Raw -Encoding UTF8 -LiteralPath $core
        Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$source}"
        $type = "$ns.PortraitTool" -as [type]
    }
    return [Activator]::CreateInstance($type)
}

function Get-PortraitPath([string]$Path) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}
$root = Get-PortraitPath $InputDir
$preview = Get-PortraitPath $PreviewDir
if ($preview.TrimEnd('\') -eq $root.TrimEnd('\')) { throw 'PreviewDir must be separate from InputDir.' }
$standalone = $null -eq $Context
if ($standalone) {
    $Context = & $PSCommandPath -LoadCore
    if (-not $PSBoundParameters.ContainsKey('ExpressionNames')) {
        $ExpressionNames = @(Get-ChildItem -LiteralPath $root -File -Filter "$($Id)_*.png" |
            Sort-Object Name | ForEach-Object { $_.BaseName.Substring($Id.Length + 1) })
    }
    $names = @($Id)
    $paths = @('')
    if ($BaseImage) { $paths[0] = Get-PortraitPath $BaseImage }
    foreach ($expr in $ExpressionNames) {
        if ($expr -notmatch '^[a-zA-Z0-9_-]+$') { throw "Invalid expression '$expr'." }
        $names += "$($Id)_$expr"
        if ($Expressions.ContainsKey($expr)) {
            if (-not $BaseImage) { throw 'Source comparison requires BaseImage.' }
            $paths += Get-PortraitPath $Expressions[$expr]
        } else { $paths += '' }
    }
    $zero = New-Object 'double[]' $names.Count
    $Context.Load($names, $paths, $TopMargin, $BackgroundTolerance, 0, 0, $zero, $zero)
}
$rows = $Context.Validate($root, $preview, $FaceRegion, $FaceCrop, $standalone)
if ($PassThru) { $rows }
else {
    $rows | Format-Table Name,Size,RGBA8,Semi,Dirty,Top,Bottom,Left,Right,InkErrors,FG,BG -AutoSize | Out-String -Width 240 | Write-Host
    $rows | Format-Table Name,AlphaDiff,Changes,ChangesBox,Outside,Pass -AutoSize | Out-String -Width 240 | Write-Host
}
if (@($rows | Where-Object { -not $_.Pass }).Count) { exit 1 }
exit 0
