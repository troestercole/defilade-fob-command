# Copies the mod and the probe into the game. Close Defilade first.
param([string]$Game = 'C:\Program Files (x86)\Steam\steamapps\common\Defilade')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (Get-Process | Where-Object Name -match '^defilade') { throw 'Defilade is running. Close it first.' }
if (-not (Test-Path "$Game\mods\DefiladeSE")) { throw "The DefiladeSE loader is not installed in $Game" }

foreach ($mod in 'fob_command', 'fob_command_probe') {
    New-Item -ItemType Directory -Force "$Game\mods\$mod" | Out-Null
    foreach ($file in Get-ChildItem "$root\$mod" -File) {
        $target = "$Game\mods\$mod\$($file.Name)"
        Copy-Item $file.FullName $target -Force
        if ((Get-FileHash $file.FullName).Hash -ne (Get-FileHash $target).Hash) { throw "Copy failed: $target" }
    }
    $version = (Get-Content "$root\$mod\mod.json" -Raw | ConvertFrom-Json).version
    "Installed $mod $version"
}
