# VISE resolves require("name") against scripts/lib; the Luau CLI needs "./name". Copy the
# shipped modules into tests/_stage with that one rewrite so tests can require("./_stage/name").
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$stage = Join-Path $PSScriptRoot "_stage"
New-Item -ItemType Directory -Force $stage | Out-Null
Get-ChildItem (Join-Path $stage "*.luau") | Remove-Item -Force
foreach ($f in Get-ChildItem (Join-Path $root "scripts\lib\*.luau")) {
    $text = [IO.File]::ReadAllText($f.FullName)
    $text = [regex]::Replace($text, 'require\("([A-Za-z0-9_]+)"\)', 'require("./$1")')
    [IO.File]::WriteAllText((Join-Path $stage $f.Name), $text)
}
