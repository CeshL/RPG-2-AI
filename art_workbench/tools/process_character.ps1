#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Audit, [switch]$Trial, [switch]$Search, [switch]$PassThru,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Id,
    [Alias('Category')][ValidateSet('player','npc','boss','enemy','mob')][string]$Preset='player',
    [string]$Candidate,
    [ValidateRange(8,2048)][int]$Width, [ValidateRange(8,2048)][int]$Height,
    [int]$AnchorX, [int]$Baseline, [int]$TargetHeight,
    [double]$PitchX, [double]$PitchY, [double]$PhaseX, [double]$PhaseY,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$LockIdle,
    [switch]$Walk, [string]$WalkA, [string]$WalkB,
    [string]$WalkPassA, [string]$WalkPassB
)
$ErrorActionPreference = 'Stop'
if ($Audit -and $Search) { throw 'Audit is read-only. Run search separately.' }
if ($Search) { $Trial = $true }
$customWalk = $WalkA -or $WalkB -or $WalkPassA -or $WalkPassB
if (!$Walk -and $customWalk) { throw 'Use -Walk with walk sources.' }
if ([bool]$WalkPassA -xor [bool]$WalkPassB) { throw 'Provide both -WalkPassA and -WalkPassB.' }
if ($TargetHeight -lt 0 -or $PitchX -lt 0 -or $PitchY -lt 0 -or [Math]::Abs($PhaseX) -gt 1 -or [Math]::Abs($PhaseY) -gt 1) {
    throw 'Invalid grid. Phase offsets are in cell units (-1..1).'
}
if ($TargetHeight -and ($PitchX -or $PitchY)) { throw 'Use TargetHeight or manual pitch.' }

$root = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$core = Join-Path $PSScriptRoot 'CharacterTool.cs'
$prop = Join-Path $PSScriptRoot 'PropTool.cs'
$ns = 'Character_' + (Get-FileHash $core).Hash + (Get-FileHash $prop).Hash
$type = "$ns.CharacterTool" -as [type]
if (!$type) {
    $shared = Get-Content -Raw -Encoding UTF8 -LiteralPath $prop
    $source = Get-Content -Raw -Encoding UTF8 -LiteralPath $core
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition "namespace $ns {$shared} namespace $ns {$source}"
    $type = "$ns.CharacterTool" -as [type]
}

# Canvas, anchor (inclusive), standard net height, destination folder.
$profiles = @{
    player = @(64,64,32,54,42,52,'player')
    npc    = @(64,64,32,54,40,48,'npcs')
    boss   = @(96,96,48,84,1,85,'enemies')
    enemy  = @(48,48,24,42,1,43,'enemies')
}
if ($Preset -eq 'mob') { $Preset = 'enemy' }
$w,$h,$ax,$line,$min,$max,$folder = $profiles[$Preset]
if ($Width)  { $w = $Width }
if ($Height) { $h = $Height }
if ($PSBoundParameters.ContainsKey('AnchorX')) { $ax = $AnchorX }
if ($PSBoundParameters.ContainsKey('Baseline')) { $line = $Baseline }
if ($min -eq 1) { $max = $line + 1 }
if ($ax -lt 0 -or $ax -ge $w -or $line -lt 0 -or $line -ge $h -or $TargetHeight -gt $line+1) {
    throw 'Invalid anchor or target height for canvas.'
}
$preview = Join-Path $root 'previews'
$dest = Join-Path $root '02_staged\sprites'
if ($Trial) {
    $preview = Join-Path $preview 'character_trial'
    $dest = Join-Path $preview 'sprites'
}
$dest = Join-Path $dest $folder
$preview = Join-Path $preview $folder

function Resolve-CharacterCandidate([string]$Name) {
    if ($Name -match '^[a-zA-Z0-9_-]+(\.png)?$') {
        $stem = $Name -replace '\.png$',''
        $Name = Join-Path $root "01_candidates\$Preset\$stem.png"
    }
    return (Get-Item -LiteralPath $Name -ErrorAction Stop).FullName
}

# Reviewed sources only. Never auto-select the latest version by date.
$batch = [ordered]@{
    player_down_idle = 'player_down_idle_v09_nb3'
    player_up_idle   = 'player_up_idle_v04_nb3'
    player_side_idle = 'player_side_idle_v04_nb3'
}
$playerWalks = @{
    player_down_idle = @('player_down_walk_a_v06_nb3', 'player_down_walk_pass_a_v06_nb3', 'player_down_walk_b_v06_nb3', 'player_down_walk_pass_b_v06_nb3')
    player_up_idle   = @('player_up_walk_a_v05_nb3',   'player_up_walk_pass_a_v07_nb3',   'player_up_walk_b_v05_nb3',   'player_up_walk_pass_b_v08_nb3')
    player_side_idle = @('player_side_walk_a_v07_nb3', 'player_side_walk_pass_a_v06_nb3', 'player_side_walk_b_v06_nb3', 'player_side_walk_pass_b_v07_nb3')
}
# Side idle bottom ink row lands on the rear boot, so anchor it at x=28 to center body & both boots over GroundShadow (x=31.5).
$playerAnchors = @{
    player_side_idle = 28
}
$playerIds = @($batch.Keys)
$includeWalk = !$Id -or $Walk
if (!$Id -and ($Candidate -or $Preset -ne 'player' -or $LockIdle -or $customWalk)) { throw 'Specify -Id for custom jobs.' }
if ($Id) {
    if (!$Candidate) {
        $Candidate = if ($batch.Contains($Id)) { $batch[$Id] } else { "$($Id)_v01" }
    }
    $batch = [ordered]@{ $Id=$Candidate }
}
$rows = foreach ($name in $batch.Keys) {
    $jobs = @(@{Id=$name; Source=$batch[$name]; Reference=$LockIdle})
    if ($includeWalk) {
        if ($LockIdle -or $name -notmatch '^(.+)_idle$') { throw 'Use -Walk with an idle ID, e.g. player_down_idle.' }
        $prefix = $Matches[1] + '_walk'
        $playerSet = $Preset -eq 'player' -and $name -in $playerIds
        $defaults = if ($playerSet) { $playerWalks[$name] } else { @("${prefix}_a_v01", '', "${prefix}_b_v01", '') }
        $sourceA = if ($WalkA) { $WalkA } else { $defaults[0] }
        $passA   = if ($WalkPassA) { $WalkPassA } else { $defaults[1] }
        $sourceB = if ($WalkB) { $WalkB } else { $defaults[2] }
        $passB   = if ($WalkPassB) { $WalkPassB } else { $defaults[3] }
        $sources = @($sourceA, $passA, $sourceB, $passB)
        for ($i = 0; $i -lt 4; $i++) {
            if ($sources[$i]) {
                $jobs += @{Id="${prefix}_$i"; Source=$sources[$i]; Reference=$name}
            } else {
                $jobs += @{Id="${prefix}_$i"; Source=$batch[$name]}
            }
        }
    }
    foreach ($job in $jobs) { $job.Path = Resolve-CharacterCandidate $job.Source }
    $idleFrame = $null
    foreach ($job in $jobs) {
        $frame = [Activator]::CreateInstance($type)
        $frame.Name = $job.Id
        $frame.Width = $w; $frame.Height = $h
        $frameAnchor = if (!$PSBoundParameters.ContainsKey('AnchorX') -and $Preset -eq 'player' -and $playerAnchors.Contains($name)) { $playerAnchors[$name] } else { $ax }
        $frame.AnchorX = $frameAnchor; $frame.Baseline = $line
        $frame.MinHeight = $min; $frame.MaxHeight = $max
        $frame.TargetHeight = $TargetHeight
        $frame.PitchX = $PitchX; $frame.PitchY = $PitchY
        $frame.PhaseX = $PhaseX; $frame.PhaseY = $PhaseY
        if ($job.Path -eq "$root\01_candidates\player\player_down_idle_v02.png" -and !$TargetHeight -and !$PitchX -and !$PitchY) {
            # Nonuniform blocks. Preserve 48 rows, register centers in source cell units.
            $frame.PitchX = 21.12
            $frame.PitchY = 1045.0 / 48
            if (!$PSBoundParameters.ContainsKey('PhaseX')) { $frame.PhaseX = -0.08 }
            if (!$PSBoundParameters.ContainsKey('PhaseY')) { $frame.PhaseY = 0.32 }
        }
        $output = Join-Path $dest "$($job.Id).png"
        $reference = ''
        if ($job.Reference) {
            $reference = Join-Path $dest "$($job.Reference).png"
            if ($job.Id -eq $job.Reference) { throw 'A frame cannot reference itself.' }
        }
        $parentFrame = if ($job.Reference) { $idleFrame } else { $null }
        $frame.Process($job.Path,$output,$preview,$reference,$parentFrame,[bool]$Audit,[bool]$Search)
        if ($includeWalk -and $job.Id -eq $name) { $idleFrame = $frame }
        if (!$Audit -and $job.Id -eq 'player_down_idle') {
            $frame.World("$root\..\assets\sprites",$output,"$preview\player_down_idle_world_mock.png")
        }
        $frame
    }
}
if ($PassThru) { $rows }
else {
    $rows | Format-Table Name,Size,Grid,NetHeight,Top,Bottom,FootX,PitchX,PitchY,PhaseX,PhaseY,Semi,Isolated,InkErrors,Drift,Pass -AutoSize | Out-String -Width 240 | Write-Host
}
if (@($rows | Where-Object { !$_.Pass }).Count) { exit 1 }
if (!$Id -and !$Audit -and $w -eq 64 -and $h -eq 64 -and $line -eq 54) {
    $type::PlayerSheet($dest, '', "$preview\player_stage2_all_preview.png")
}
exit 0
