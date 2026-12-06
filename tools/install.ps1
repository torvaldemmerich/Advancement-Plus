# Mirror the workspace addon into the game's AddOns folder (maintainer tool; players install the folder by hand).
# Usage: pwsh tools/install.ps1 [-GameDir C:\Games\CoaCore]
# Replaces Interface\AddOns\AdvancementPlus completely (files removed from the workspace are removed there too).
# SavedVariables live in WTF\, not in the addon folder, so settings are kept.
#
# The addon was first called CoAPlanner. If that folder is still installed it is removed (both would load), and its
# saved settings (WTF\Account\*\SavedVariables\CoAPlanner.lua) are copied once to AdvancementPlus.lua.
param(
    [string]$GameDir = "C:\Games\CoaCore"
)
$ErrorActionPreference = "Stop"

$name = "AdvancementPlus"
$source = Join-Path $PSScriptRoot "..\$name" | Resolve-Path
$addons = Join-Path $GameDir "Interface\AddOns"
$target = Join-Path $addons $name

if (-not (Test-Path (Join-Path $source "$name.toc"))) { throw "No $name.toc in $source" }
if (-not (Test-Path $addons)) { throw "AddOns folder not found: $addons" }

# robocopy /MIR makes the target an exact copy; exit codes below 8 mean success.
robocopy $source $target /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }

# Old name: remove the old addon folder, carry the saved settings over (once, never overwriting).
$legacy = Join-Path $addons "CoAPlanner"
if (Test-Path (Join-Path $legacy "CoAPlanner.toc")) {
    Remove-Item -Recurse -Force $legacy
    Write-Output "Removed the old addon folder $legacy"
}
$accounts = Join-Path $GameDir "WTF\Account"
if (Test-Path $accounts) {
    Get-ChildItem $accounts -Directory | ForEach-Object {
        $sv = Join-Path $_.FullName "SavedVariables"
        $old = Join-Path $sv "CoAPlanner.lua"
        $new = Join-Path $sv "$name.lua"
        if ((Test-Path $old) -and -not (Test-Path $new)) {
            $text = [System.IO.File]::ReadAllText($old)
            $text = [regex]::Replace($text, "(?m)^CoAPlannerDB\s*=", "AdvancementPlusDB =")
            [System.IO.File]::WriteAllText($new, $text)
            Write-Output "Copied saved settings to $new"
        }
    }
}

$version = (Select-String -Path (Join-Path $target "$name.toc") -Pattern "^## Version:\s*(.+)$").Matches[0].Groups[1].Value
Write-Output "Installed $name $version to $target"
