# Builds the plugin and installs a copy into Stream Deck's Plugins folder, then restarts it.
# A copy rather than "streamdeck link", so Stream Deck runs a finished build and keeps its logs out of the repo.
# Run from a normal PowerShell window: .\streamdeck\plugin\tools\install.ps1
$ErrorActionPreference = 'Stop'
# The Elgato CLI is always run from this project (bun run), never fetched: an npm package called "streamdeck" is unrelated.
$root = Split-Path $PSScriptRoot -Parent
$uuid = 'com.dlac101.skipanel'
$source = Join-Path $root "$uuid.sdPlugin"
$target = Join-Path $env:APPDATA "Elgato\StreamDeck\Plugins\$uuid.sdPlugin"

Push-Location $root
try {
    bun run build
    if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }

    # Replace an old link (junction) with a real folder.
    $existing = Get-Item $target -ErrorAction SilentlyContinue
    if ($existing -and $existing.LinkType) { bun run streamdeck unlink $uuid | Out-Null; if (Test-Path $target) { $existing.Delete() } }

    # Stop the plugin so its files aren't in use, copy, then start it again.
    bun run streamdeck stop $uuid 2>$null | Out-Null
    robocopy $source $target /MIR /XD logs /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Copy failed (robocopy $LASTEXITCODE)." }
    bun run streamdeck restart $uuid
    Write-Host "Installed $uuid to $target"
}
finally {
    Pop-Location
}
