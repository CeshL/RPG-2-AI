#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Audit,
    [int]$MainAlpha = 237,
    [int]$HudAlpha = 209,
    [int]$SlotNormalAlpha = 224,
    [int]$SlotActiveAlpha = 235,
    [string]$CandDir,
    [string]$OutDir,
    [string]$PreviewDir,
    [switch]$PassThru
)
$ErrorActionPreference = 'Stop'

$wbRoot = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$projRoot = [IO.Path]::GetFullPath("$wbRoot\..")
if (!$CandDir) { $CandDir = Join-Path $wbRoot '01_candidates\ui' }
if (!$OutDir) { $OutDir = Join-Path $wbRoot '02_staged\ui' }
if (!$PreviewDir) { $PreviewDir = Join-Path $wbRoot 'previews' }

$core = Join-Path $PSScriptRoot 'UiTool.cs'
$ns = 'Ui_' + (Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
$type = "$ns.UiTool" -as [type]
if (!$type) {
    $source = Get-Content -Encoding UTF8 -Raw -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {`r`n$source`r`n}"
    $type = "$ns.UiTool" -as [type]
}

$rows = $type::RunBatch($projRoot, $CandDir, $OutDir, $PreviewDir, [bool]$Audit, $MainAlpha, $HudAlpha, $SlotNormalAlpha, $SlotActiveAlpha)
$failed = @($rows | Where-Object { !$_.Pass }).Count

if ($PassThru) {
    $rows
} else {
    $rows | Format-Table Name, Size, Format, InteriorAlpha, Margin, Dirty, BorderSemi, SymErr, StretchErr, Pass -AutoSize | Out-String -Width 200 | Write-Host
}

if ($failed) { exit 1 }
exit 0
