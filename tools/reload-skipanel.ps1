# Restarts SkiPanel inside the running game through the dev bridge (same as Ctrl+Home, but only this mod).
# Needs dev_bridge = true in config.lua and a game that already has SkiPanel running.
& "$PSScriptRoot\run-in-game.ps1" -Code 'RestartCurrentMod(); out("SkiPanel restart queued")'
