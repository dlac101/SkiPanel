# Builds dist\SkiPanel-<date>.zip: SkiPanel plus the UE4SS loader from the local game install, laid out like the
# game folder so friends only merge one folder. See tools\package-readme.txt for what they are told.
#   powershell -File tools\package.ps1 [-GameDir <...\skieogame>]
# Left out on purpose: UE4SS.pdb/log/imgui.ini, the dev bridge folder, saved.lua, the Stream Deck plugin.
# Changed in the copy only: UE4SS console windows off, hot reload off, dev_bridge and stream_deck_link off.
param(
    [string]$GameDir = "A:\Program Files (x86)\Steam\steamapps\common\skieogame"
)
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$win64 = Join-Path $GameDir "SkiResortSimulator\Binaries\Win64"
if (-not (Test-Path (Join-Path $win64 "ue4ss\UE4SS.dll"))) { throw "UE4SS not found under $win64" }

$name = "SkiPanel-" + (Get-Date -Format "yyyy-MM-dd")
$dist = Join-Path $repo "dist"
$stage = Join-Path $dist $name
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
$out64 = Join-Path $stage "SkiResortSimulator\Binaries\Win64"
New-Item -ItemType Directory -Force (Join-Path $out64 "ue4ss\Mods") | Out-Null

# The loader: proxy DLL + the ue4ss folder, without debug symbols, logs and the SkiPanel junction.
Copy-Item (Join-Path $win64 "dwmapi.dll") $out64
$skipTop = @("UE4SS.pdb", "UE4SS.log", "imgui.ini", "Mods")
Get-ChildItem (Join-Path $win64 "ue4ss") | Where-Object { $skipTop -notcontains $_.Name } |
    ForEach-Object { Copy-Item $_.FullName (Join-Path $out64 "ue4ss") -Recurse }
Get-ChildItem (Join-Path $win64 "ue4ss\Mods") | Where-Object { $_.Name -ne "SkiPanel" } |
    ForEach-Object { Copy-Item $_.FullName (Join-Path $out64 "ue4ss\Mods") -Recurse }

# SkiPanel from the repo (tracked files only matter: Scripts + enabled.txt).
$modOut = Join-Path $out64 "ue4ss\Mods\SkiPanel"
New-Item -ItemType Directory -Force $modOut | Out-Null
Copy-Item (Join-Path $repo "mod\SkiPanel\Scripts") $modOut -Recurse
Copy-Item (Join-Path $repo "mod\SkiPanel\enabled.txt") $modOut

function Set-Line([string]$Path, [string]$Pattern, [string]$Replacement) {
    $text = [IO.File]::ReadAllText($Path)
    $new = [regex]::Replace($text, $Pattern, $Replacement, "Multiline")
    if ($new -eq $text) { throw "Nothing matched '$Pattern' in $Path" }
    [IO.File]::WriteAllText($Path, $new, (New-Object Text.UTF8Encoding($false)))
}
# No developer windows or hot reload for players.
$ini = Join-Path $out64 "ue4ss\UE4SS-settings.ini"
foreach ($key in "ConsoleEnabled", "GuiConsoleEnabled", "GuiConsoleVisible", "EnableHotReloadSystem") {
    Set-Line $ini "^$key\s*=\s*\d+" "$key = 0"
}
# Developer-only mods off.
$modsTxt = Join-Path $out64 "ue4ss\Mods\mods.txt"
foreach ($mod in "KismetDebuggerMod", "EventViewerMod", "LineTraceMod") {
    Set-Line $modsTxt "^$mod\s*:\s*1" "$mod : 0"
}
# SkiPanel: no dev bridge, no Stream Deck link (the plugin is not in this package).
$cfg = Join-Path $modOut "Scripts\skipanel\config.lua"
Set-Line $cfg "^(\s*)dev_bridge = true," '$1dev_bridge = false,'
Set-Line $cfg "^(\s*)stream_deck_link = true," '$1stream_deck_link = false,'

Copy-Item (Join-Path $PSScriptRoot "package-readme.txt") (Join-Path $stage "README - how to install.txt")
Copy-Item (Join-Path $repo "docs\guide.html") (Join-Path $stage "SkiPanel guide.html")

$zip = Join-Path $dist "$name.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip
$size = [math]::Round((Get-Item $zip).Length / 1MB, 1)
"Built $zip ($size MB)"
