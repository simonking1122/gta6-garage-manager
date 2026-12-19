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
$build = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
# the commit too, when this is a git checkout and git is installed; a ZIP download has neither
$rev = $null
if ((Get-Command git -ErrorAction SilentlyContinue) -and (Test-Path (Join-Path $root ".git"))) {
    try { $rev = & git -C $root rev-parse --short HEAD 2>$null } catch { $rev = $null }
}
if ($rev) { $build = "$rev $build" }
$driver = Get-Content (Join-Path $root "scripts\garages.luau") -Raw
[IO.File]::WriteAllText((Join-Path $GameScripts "garages.luau"), $driver.Replace("@BUILD@", $build), (New-Object Text.UTF8Encoding $false))
$copied += "garages.luau ($build)"

# Segoe UI from this machine's own Windows fonts (not redistributed): the app's text in the phone.
New-Item -ItemType Directory -Force (Join-Path $GameScripts "garages\fonts") | Out-Null
foreach ($font in @("segoeui.ttf", "segoeuib.ttf")) {
    $src = Join-Path $env:WINDIR ("Fonts\" + $font)
    if (Test-Path $src) {
        Copy-Item $src (Join-Path $GameScripts "garages\fonts\")
        $copied += "garages\fonts\" + $font
    } else {
        Write-Output ("font not found, overlay font will be used: " + $src)
    }
}

foreach ($old in @("garage_probe.luau", "garages_input_probe.luau", "garages_phone_probe.luau", "name_probe.luau", "garage_loc_probe.luau")) {
    $probe = Join-Path $GameScripts $old
    if (Test-Path $probe) {
        Remove-Item $probe -Force
        Write-Output ("removed " + $old)
    }
}

Write-Output ("installed to {0}:" -f $GameScripts)
$copied | ForEach-Object { Write-Output ("  " + $_) }
