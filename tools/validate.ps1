# Runs the VISE Luau validator in strict mode over the shipped scripts. The validator checks
# that every require("x") exists in scripts/lib next to the file, and two of ours (phone_app,
# game_ui) ship with VISE, not with us: the files are checked in a temp tree that also holds
# copies of those two bundle libraries. The natives profile lives in the game folder.
param(
    [string]$Natives = "C:\Games\GTAVI\vodka-075\profiles\natives.1.0.2.1.json",
    [string]$BundleLib = "C:\Games\GTAVI\vodka-075\scripts\lib"
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("garages-validate-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force (Join-Path $tmp "scripts\lib") | Out-Null
try {
    Copy-Item (Join-Path $root "scripts\garages.luau") (Join-Path $tmp "scripts\")
    Copy-Item (Join-Path $root "scripts\lib\garages_*.luau") (Join-Path $tmp "scripts\lib\")
    foreach ($lib in @("phone_app.luau", "game_ui.luau")) {
        $src = Join-Path $BundleLib $lib
        if (Test-Path $src) { Copy-Item $src (Join-Path $tmp "scripts\lib\") }
    }
    $files = @(Join-Path $tmp "scripts\garages.luau") + @(Get-ChildItem (Join-Path $tmp "scripts\lib\garages_*.luau") | ForEach-Object { $_.FullName })
    & python -I (Join-Path $root "tools\validate-luau-scripts.py") @files --natives $Natives --strict
    $code = $LASTEXITCODE
    # The real compiler too: the native validator and luau-analyze both pass syntax VISE's Luau rejects.
    $compiler = Join-Path $root "tools\luau\luau-compile.exe"
    if ($code -eq 0 -and (Test-Path $compiler)) {
        foreach ($f in $files) {
            $out = & $compiler $f 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Output ("COMPILE FAIL " + $f)
                Write-Output $out
                $code = 1
            }
        }
        if ($code -eq 0) { Write-Output ("compiled " + $files.Count + " file(s) with luau-compile") }
    }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
exit $code
