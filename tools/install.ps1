# Mirror the workspace addon into the game's AddOns folder.
# Usage: pwsh tools/install.ps1 [-GameDir C:\Games\CoaCore]
# Replaces Interface\AddOns\CoAPlanner completely (files removed from the workspace are removed there too).
# SavedVariables live in WTF\, not in the addon folder, so settings are kept.
param(
    [string]$GameDir = "C:\Games\CoaCore"
)
$ErrorActionPreference = "Stop"

$source = Join-Path $PSScriptRoot "..\CoAPlanner" | Resolve-Path
$addons = Join-Path $GameDir "Interface\AddOns"
$target = Join-Path $addons "CoAPlanner"

if (-not (Test-Path (Join-Path $source "CoAPlanner.toc"))) { throw "No CoAPlanner.toc in $source" }
if (-not (Test-Path $addons)) { throw "AddOns folder not found: $addons" }

# robocopy /MIR makes the target an exact copy; exit codes below 8 mean success.
robocopy $source $target /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }

$version = (Select-String -Path (Join-Path $target "CoAPlanner.toc") -Pattern "^## Version:\s*(.+)$").Matches[0].Groups[1].Value
Write-Output "Installed CoAPlanner $version to $target"
