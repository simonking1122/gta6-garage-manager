# Downloads the Luau command-line runtime used by tests/run.ps1 into tools/luau/.
# Source: the latest release of https://github.com/luau-lang/luau (MIT).
param([string]$Tag = "latest")
$ErrorActionPreference = "Stop"
$dest = Join-Path $PSScriptRoot "luau"
$headers = @{ "User-Agent" = "gta6-garage-manager-get-luau" }
$api = if ($Tag -eq "latest") { "https://api.github.com/repos/luau-lang/luau/releases/latest" } else { "https://api.github.com/repos/luau-lang/luau/releases/tags/$Tag" }
$release = Invoke-RestMethod -Uri $api -Headers $headers
$asset = $release.assets | Where-Object { $_.name -eq "luau-windows.zip" } | Select-Object -First 1
if (-not $asset) { throw "luau-windows.zip not found in release $($release.tag_name)" }
New-Item -ItemType Directory -Force $dest | Out-Null
$zip = Join-Path $dest "luau-windows.zip"
Write-Host "Downloading $($asset.name) ($([math]::Round($asset.size/1MB,1)) MB) from release $($release.tag_name)"
Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -Headers $headers
Expand-Archive -Path $zip -DestinationPath $dest -Force
Remove-Item $zip
$exe = Join-Path $dest "luau.exe"
if (-not (Test-Path $exe)) { throw "luau.exe missing after extraction" }
Set-Content -Path (Join-Path $dest "VERSION") -Value $release.tag_name -Encoding ascii
Write-Host $exe
