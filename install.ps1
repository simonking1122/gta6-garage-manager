# Installs the Garages phone app into the VISE scripts folder. Validates first; copies nothing
# when validation fails. VISE hot-loads the files while the game runs.
param(
    [string]$GameScripts = "C:\Games\GTAVI\vodka-075\scripts"
)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

& powershell -ExecutionPolicy Bypass -File (Join-Path $root "tools\validate.ps1") -BundleLib (Join-Path $GameScripts "lib")
if ($LASTEXITCODE -ne 0) {
    Write-Error "validation failed; nothing installed"
    exit 1
}

New-Item -ItemType Directory -Force (Join-Path $GameScripts "lib") | Out-Null
New-Item -ItemType Directory -Force (Join-Path $GameScripts "garages") | Out-Null

$copied = @()
# libraries first, so the driver never loads against a missing or older module
foreach ($f in Get-ChildItem (Join-Path $root "scripts\lib\garages_*.luau")) {
    Copy-Item $f.FullName (Join-Path $GameScripts "lib\")
    $copied += "lib\" + $f.Name
}
Copy-Item (Join-Path $root "scripts\garages\icon.png") (Join-Path $GameScripts "garages\")
$copied += "garages\icon.png"
Copy-Item (Join-Path $root "scripts\garages.luau") $GameScripts
$copied += "garages.luau"

$probe = Join-Path $GameScripts "garage_probe.luau"
if (Test-Path $probe) {
    Remove-Item $probe -Force
    Write-Output "removed garage_probe.luau"
}

Write-Output ("installed to {0}:" -f $GameScripts)
$copied | ForEach-Object { Write-Output ("  " + $_) }
