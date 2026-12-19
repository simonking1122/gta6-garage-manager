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
# The driver too, for tests/driver_*.test.luau: it reads a `vise` global the game provides, so the
# staged copy takes it from the stub, and the test doubles in tests/driver stand in for VISE's own
# phone_app and game_ui libraries. A module must return a value, hence the last line; line numbers
# in the staged driver are one higher than in scripts\garages.luau.
foreach ($f in Get-ChildItem (Join-Path $PSScriptRoot "driver\*.luau")) {
    Copy-Item $f.FullName $stage
}
$driver = [IO.File]::ReadAllText((Join-Path $root "scripts\garages.luau"))
$driver = [regex]::Replace($driver, 'require\("([A-Za-z0-9_]+)"\)', 'require("./$1")')
[IO.File]::WriteAllText((Join-Path $stage "garages_driver.luau"), "local vise = require(`"./vise_stub`")`n" + $driver + "`nreturn true`n")
