# install.ps1 must work from a plain folder: a ZIP download from GitHub has no .git, and the machine
# may have no git at all. Copies the tree (without .git) to a temp folder, installs into a temp game
# scripts folder, and checks the driver landed with a build stamp.
$ErrorActionPreference = "Continue"
$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("garages-install-test-" + [guid]::NewGuid().ToString("N"))
$copy = Join-Path $tmp "repo"
$game = Join-Path $tmp "game\scripts"
New-Item -ItemType Directory -Force $copy, $game | Out-Null
try {
    foreach ($item in Get-ChildItem $root -Force | Where-Object { $_.Name -notin @(".git", ".superpowers") }) {
        Copy-Item $item.FullName $copy -Recurse -Force
    }
    # the two libraries VISE itself ships, which the validator wants beside ours
    $bundle = "C:\Games\GTAVI\vodka-075\scripts\lib"
    New-Item -ItemType Directory -Force (Join-Path $game "lib") | Out-Null
    foreach ($lib in @("phone_app.luau", "game_ui.luau")) {
        if (-not (Test-Path (Join-Path $bundle $lib))) { Write-Output "skip: no VISE install at $bundle"; exit 0 }
        Copy-Item (Join-Path $bundle $lib) (Join-Path $game "lib\")
    }
    # with git off the PATH as well: the stamp is then the date alone
    $env:PATH = (($env:PATH -split ";") | Where-Object { $_ -notmatch "\\Git\\" }) -join ";"
    & powershell -ExecutionPolicy Bypass -File (Join-Path $copy "install.ps1") -GameScripts $game 2>&1 | Select-Object -Last 3 | ForEach-Object { Write-Output "  install: $_" }
    $code = $LASTEXITCODE
    $driver = Join-Path $game "garages.luau"
    if ($code -ne 0) { Write-Output "FAIL install.ps1 exited $code"; exit 1 }
    if (-not (Test-Path $driver)) { Write-Output "FAIL the driver was not installed"; exit 1 }
    if ((Get-Content $driver -Raw) -match "@BUILD@") { Write-Output "FAIL the driver has no build stamp"; exit 1 }
    Write-Output "ok install_works_without_git"
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
