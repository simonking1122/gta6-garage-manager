# Runs every tests\*.test.luau with the Luau CLI from tools\luau (see tools\get-luau.ps1).
$ErrorActionPreference = "Stop"
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "stage.ps1")
$root = Split-Path $PSScriptRoot -Parent
$luau = Join-Path $root "tools\luau\luau.exe"
if (-not (Test-Path $luau)) { throw "tools\luau\luau.exe not found: run tools\get-luau.ps1 first" }
$failed = 0
Get-ChildItem (Join-Path $root "tests") -Filter "*.test.luau" | Sort-Object Name | ForEach-Object {
    Write-Host "== $($_.Name)"
    & $luau $_.FullName
    if ($LASTEXITCODE -ne 0) { $failed++ }
}
if ($failed -gt 0) { Write-Host "$failed test file(s) failed"; exit 1 }
Write-Host "all test files passed"
