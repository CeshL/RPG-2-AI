#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Audit, [switch]$Trial, [switch]$PassThru, [switch]$PairOnly,
    [string]$Id, [switch]$Search,
    [ValidateRange(26,28)][int]$Width, [ValidateRange(26,28)][int]$Height,
    [ValidateRange(-1,1)][double]$PhaseX, [ValidateRange(-1,1)][double]$PhaseY
)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot\..")
$core=Join-Path $PSScriptRoot 'IconTool.cs'
$ns='Icons_'+(Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
$type="$ns.IconTool" -as [type]
if (!$type) {
    $source=Get-Content -Encoding UTF8 -Raw -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$source}"
    $type="$ns.IconTool" -as [type]
}
# Sheet order, target outer span X/Y (0 = fit width proportionally), phase X/Y, automatic search
$jobs=@(
    @('pine_herb',26,28,0.2,-0.2,$false),
    @('blue_crystal_ore',27,28,0.4,-0.2,$false),
    @('healing_potion',26,28,0,-0.2,$false),
    @('sea_breeze_blade',28,28,0,-0.2,$false),
    @('ancient_tree_charm',0,28,0.45,0.05,$false),
    @('treant_heart_ring',27,28,0.2,0,$false),
    @('gale_cleaver_blade',28,28,0,0.2,$false),
    @('tide_triple_bow',0,28,-0.35,0.25,$false),
    @('zephyr_stride_cloak',28,26,0.4,-0.2,$false)
)
$tuning=@('Width','Height','PhaseX','PhaseY').Where({$PSBoundParameters.ContainsKey($_)}).Count
if (($tuning -or $Search) -and !$Id) { throw 'Use -Trial -Id for tuning.' }
if ($Id -and (!$Trial -or $Id -notin $jobs.ForEach({$_[0]}))) { throw 'Expected -Trial and a known icon ID.' }
if ($Audit -and $Trial) { throw 'Audit reads staged icons only.' }
$pair='ancient_tree_charm','tide_triple_bow'
if ($PairOnly -and ($Id -or $Trial -or $Audit)) { throw 'Use -PairOnly alone to refresh 05 and 08.' }
if ($Id -in $pair -and ($Width -or ($Height -and $Height -ne 28))) { throw '05 and 08 use a fixed height of 28 and proportional width.' }
$preview=Join-Path $root 'previews'
$dest=Join-Path $root '02_staged\icons'
if ($Trial) {
    $preview=Join-Path $preview 'icon_trial'
    $dest=Join-Path $preview 'icons'
}
if (!$Audit) {
    $sheet=$type::Split((Join-Path $root '01_candidates\icons\icons_sheet_v01.png'))
    [void][IO.Directory]::CreateDirectory($dest)
    [void][IO.Directory]::CreateDirectory($preview)
    for ($i=0;$i -lt $jobs.Count;$i++) {
        $name,$w,$h,$px,$py,$auto=$jobs[$i]
        if ($Id -and $Id -ne $name) { continue }
        $icon=$sheet[$i]
        if ($PairOnly -and $name -notin $pair) {
            # Preflight the seven reviewed PNGs, then reuse those exact pixels in both previews.
            $icon.Audit($name,(Join-Path $dest "$name.png"))
            if (!$icon.Pass) { throw "Invalid staged PNG for $name" }
            continue
        }
        $sweep=''
        if ($Id) {
            if ($Width) { $w=$Width }
            if ($Height) { $h=$Height }
            if ($PSBoundParameters.ContainsKey('PhaseX')) { $px=$PhaseX }
            if ($PSBoundParameters.ContainsKey('PhaseY')) { $py=$PhaseY }
            if ($tuning) { $auto=$false }
            if ($Search) { $auto=$true; $sweep=Join-Path $preview "${name}_sweep.png" }
        }
        $icon.Generate($name,$w,$h,$px,$py,$auto,$sweep)
        if (!$Trial -and !$icon.Ready()) { throw "Check $name with -Trial before refreshing the batch." }
    }
}
$rows=for ($i=0;$i -lt $jobs.Count;$i++) {
    $name=$jobs[$i][0]
    if ($Id -and $Id -ne $name) { continue }
    $path=Join-Path $dest "$name.png"
    if ($Audit) { $icon=[Activator]::CreateInstance($type) }
    elseif ($PairOnly -and $name -notin $pair) { $sheet[$i]; continue }
    else {
        $icon=$sheet[$i]
        $icon.Save($path)
    }
    $icon.Audit($name,$path)
    $icon
}
if (!$Audit) { $type::Preview(@($rows),$preview) }
if ($PassThru) { $rows }
else {
    $fields='Name','Size','Format','Box','Margin','Semi','Dirty','Isolated','Components','InkErrors','Holes','LargestHole'
    if (!$Audit) { $fields+='PhaseX','PhaseY' }
    $fields+='Pass'
    $rows | Format-Table -Property $fields -AutoSize | Out-String -Width 220 | Write-Host
}
if (@($rows | Where-Object { !$_.Pass }).Count) { exit 1 }
exit 0
