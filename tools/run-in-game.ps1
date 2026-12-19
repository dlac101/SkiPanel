# Runs a Lua snippet inside the running game through SkiPanel's dev bridge and prints the result.
# Inside the snippet, out(...) adds a line to the result, and a returned value is printed too.
#   .\tools\run-in-game.ps1 -Code 'return FindFirstOf("PlayerController"):GetFullName()'
#   .\tools\run-in-game.ps1 -File probe.lua -TimeoutSec 120
param(
    [string]$Code,
    [string]$File,
    [int]$TimeoutSec = 30
)
$ErrorActionPreference = 'Stop'

if ($File) { $Code = Get-Content -Raw -LiteralPath $File }
if (-not $Code) { throw 'Give -Code or -File.' }

$bridge = Join-Path $PSScriptRoot '..\mod\SkiPanel\bridge'
New-Item -ItemType Directory -Force $bridge | Out-Null
$inPath = Join-Path $bridge 'in.lua'
$outPath = Join-Path $bridge 'out.txt'

$id = [guid]::NewGuid().ToString('N').Substring(0, 8)
Remove-Item $outPath -ErrorAction SilentlyContinue
$tmp = Join-Path $bridge 'in.tmp'
[IO.File]::WriteAllText($tmp, "-- id: $id`n$Code")
Move-Item -Force $tmp $inPath

$deadline = (Get-Date).AddSeconds($TimeoutSec)
while ((Get-Date) -lt $deadline) {
    if (Test-Path $outPath) {
        $text = Get-Content -Raw $outPath
        if ($text -match "^id: $id") { $text; exit 0 }
    }
    Start-Sleep -Milliseconds 200
}
Remove-Item $inPath -ErrorAction SilentlyContinue
throw "No answer within $TimeoutSec s. Is the game running, SkiPanel loaded with dev_bridge = true, and mods reloaded (Ctrl+Home)?"
