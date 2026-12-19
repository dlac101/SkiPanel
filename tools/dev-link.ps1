# Links this repo's mod folder into the game's UE4SS Mods folder (a directory junction),
# so edits here are live in game after a mod reload. Run once after installing UE4SS.
param(
    [string]$GameDir = 'A:\Program Files (x86)\Steam\steamapps\common\skieogame'
)
$ErrorActionPreference = 'Stop'

$source = Join-Path $PSScriptRoot '..\mod\SkiPanel' | Resolve-Path
$modsDir = Join-Path $GameDir 'SkiResortSimulator\Binaries\Win64\ue4ss\Mods'
if (-not (Test-Path $modsDir)) { throw "UE4SS Mods folder not found: $modsDir (install UE4SS first)" }

$target = Join-Path $modsDir 'SkiPanel'
if (Test-Path $target) {
    $item = Get-Item $target -Force
    if ($item.LinkType -eq 'Junction') { Write-Host "Already linked: $target -> $($item.Target)"; return }
    throw "$target exists and is not a junction. Move it away first."
}
New-Item -ItemType Junction -Path $target -Target $source | Out-Null
Write-Host "Linked $target -> $source"
