# Runs the VISE Luau validator in strict mode over the shipped scripts (or the paths given).
# The natives profile lives in the game folder; override with -Natives.
param(
    [string[]]$Paths = @("scripts"),
    [string]$Natives = "C:\Games\GTAVI\vodka-075\profiles\natives.1.0.2.1.json"
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
& python -I (Join-Path $root "tools\validate-luau-scripts.py") @Paths --natives $Natives --strict
exit $LASTEXITCODE
