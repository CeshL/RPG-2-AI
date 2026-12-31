#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Audit,
    [switch]$DoorsOnly,
    [switch]$Trial,
    [switch]$Search,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Id,
    [ValidateSet('buildings','nature')][string]$Category='buildings',
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Candidate,
    [int]$Width, [int]$Height, [int]$Baseline, [int]$Bottom,
    [double]$PitchX, [double]$PitchY, [double]$PhaseX, [double]$PhaseY,
    [switch]$Tree,
    [switch]$PassThru
)
$ErrorActionPreference='Stop'
if ($DoorsOnly -and ($Id -or $Search -or $Trial -or $Audit)) { throw 'Use -DoorsOnly alone with the reviewed T1-3 batch.' }
$root=[IO.Path]::GetFullPath("$PSScriptRoot\..")
$core=Join-Path $PSScriptRoot 'SpriteTool.cs'
$ns='Sprite_'+(Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash
$type="$ns.SpriteTool" -as [type]
if (!$type) {
    $source=Get-Content -Encoding UTF8 -Raw -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$source}"
    $type="$ns.SpriteTool" -as [type]
}
# Name, category, W, H, baseline, end, grid X/Y, phase X/Y, tree, 6x crop
$jobs=@(
    @('blacksmith_shop','buildings',168,148,140,144,7.54,7.41,0,-0.27,$false,@(26,76,112,72)),
    @('sea_breeze_tavern','buildings',156,140,134,137,8.18,7.91,-0.11,-0.16,$false,@(26,77,104,63)),
    @('harbor_cottage','buildings',124,116,110,113,10.25,9.7,-3.7,-0.13,$false,@(24,57,80,59)),
    @('pine_tree','nature',64,80,74,74,18.1,17.6,0,-0.06,$true,@(0,0,64,80))
)
if (!$Id -and @('Candidate','Width','Height','Baseline','Bottom','PitchX','PitchY','PhaseX','PhaseY','Category','Tree').Where({$PSBoundParameters.ContainsKey($_)}).Count) {
    throw 'Use -Id for single-sprite parameters.'
}
if (!$Trial -and ($Search -or $Id -in $jobs.ForEach({ $_[0] }))) {
    throw 'Use -Trial for phase search or single-item overrides of a T1-3 slot. Update the batch recipe to refresh all previews together.'
}
if ($Id) {
    if (!$Bottom) { $Bottom=$Baseline }
    if ($Width -lt 10 -or $Height -lt 10 -or !$Baseline) { throw 'Specify Width, Height and Baseline.' }
    $jobs=,@($Id,$Category,$Width,$Height,$Baseline,$Bottom,$PitchX,$PitchY,$PhaseX,$PhaseY,[bool]$Tree,@())
}
$preview=Join-Path $root 'previews'
$dest=Join-Path $root '02_staged\sprites'
if ($Trial) {
    $preview=Join-Path $preview 'sprite_trial'
    $dest=Join-Path $preview 'sprites'
}
[void][IO.Directory]::CreateDirectory($preview)
# The two approved corrections are tied to the reviewed sources and fixed grid.
# A custom job or a phase sweep must show the raw sampling result.
$doorSources=@{
    blacksmith_shop='05057C112EA137E89A574DEB30CA9D7FA8FFA3441FB9D86181DD9A80A4450544'
    sea_breeze_tavern='4EC6D74244BAD06E6663F321C7F5B5BD6C5081C91B52D4E2B014FB73366E06A6'
}
if (!$Id -and !$Search) {
    foreach ($door in $doorSources.Keys) {
        $src=Join-Path $root "01_candidates\buildings\${door}_v01.png"
        if ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -ne $doorSources[$door]) {
            throw "New source for $door. Recheck the handle positions before enabling mirror correction."
        }
    }
}
$rows=foreach ($job in $jobs) {
    $name,$folder,$w,$h,$y,$last,$dx,$dy,$px,$py,$pine,$crop=$job
    $stem="$($name)_v01"
    if ($Candidate -and $Id) { $stem=$Candidate }
    $inputFile=Join-Path $root "01_candidates\$folder\$stem.png"
    $outputFile=Join-Path $dest "$folder\$name.png"
    if (!$Audit) { [void][IO.Directory]::CreateDirectory((Split-Path $outputFile)) }
    $sprite=[Activator]::CreateInstance($type)
    $sprite.MirrorHandles=(!$Id -and !$Search -and $doorSources.ContainsKey($name))
    $readOnly=$Audit -or ($DoorsOnly -and !$sprite.MirrorHandles)
    $sprite.Process($name,$inputFile,$outputFile,$readOnly,$pine,$w,$h,$y,$last,$dx,$dy,$px,$py,[bool]$Search)
    $sprite.Compare($preview,$crop)
    $sprite
}
$failed=@($rows | Where-Object { !$_.Pass }).Count
if (!$Id -and !$failed) { $type::Suite($rows,$preview) }
if ($PassThru) { $rows }
else {
    $rows | Format-Table Name,Size,Format,Semi,Dirty,Isolated,Components,InkErrors,Gaps,Y,Delta,Bottom,FootX,Box,PhaseX,PhaseY,HandleErrors,Pass -AutoSize | Out-String -Width 240 | Write-Host
}
if ($failed) { exit 1 }
exit 0
