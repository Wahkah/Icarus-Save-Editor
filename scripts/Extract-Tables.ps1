<#
.SYNOPSIS
    Pulls the data tables this editor needs out of an Icarus installation.

.DESCRIPTION
    The editor ships no game data. It needs six tables — items, their names,
    durability, mods, stats and buffs — which live inside the game's data.pak.
    This script extracts them to game_tables\, from where
    `dart run tool/generate_tables.dart` turns them into Dart lookups.

    Only the generated Dart is committed; the extracted tables stay local, so
    game content is never redistributed.

    Re-run both steps after a game update, or the editor will not know about
    newly added items.

.PARAMETER IcarusPath
    Root of the Icarus install, the folder containing Icarus\Content\Data.
    Located automatically from the Steam library when omitted.

.PARAMETER UnrealPak
    Path to UnrealPak.exe. Needed because a .pak is an archive, not plain files.
    Get it from https://github.com/allcoolthingsatoneplace/UnrealPakTool

.EXAMPLE
    .\scripts\Extract-Tables.ps1 -UnrealPak C:\tools\UnrealPakTool\UnrealPak.exe
#>
[CmdletBinding()]
param(
    [string]$IcarusPath,
    [Parameter(Mandatory = $true)][string]$UnrealPak
)

$ErrorActionPreference = 'Stop'

$tables = @(
    'D_ItemsStatic',     # every item in the game
    'D_Itemable',        # the name a player sees
    'D_Durable',         # maximum durability
    'D_Alterations',     # item mods
    'D_Stats',           # the stat vocabulary
    'D_ModifierStates'   # player buffs and debuffs
)

function Find-Icarus {
    # Steam records extra library folders here; the game is often not on C:.
    $roots = @()
    $vdf = Join-Path ${env:ProgramFiles(x86)} 'Steam\steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        Get-Content $vdf | Select-String -Pattern '"path"' | ForEach-Object {
            $roots += (($_ -replace '.*"path"\s*"', '') -replace '"', '').Replace('\\', '\')
        }
    }
    $roots += (Join-Path ${env:ProgramFiles(x86)} 'Steam')

    foreach ($root in ($roots | Select-Object -Unique)) {
        $candidate = Join-Path $root 'steamapps\common\Icarus'
        if (Test-Path (Join-Path $candidate 'Icarus\Content\Data\data.pak')) {
            return $candidate
        }
    }

    throw 'Could not find Icarus. Pass -IcarusPath with the install folder.'
}

if (-not $UnrealPak -or -not (Test-Path $UnrealPak)) {
    throw "UnrealPak.exe not found at '$UnrealPak'."
}

if (-not $IcarusPath) {
    $IcarusPath = Find-Icarus
    Write-Host "Found Icarus at $IcarusPath"
}

$pak = Join-Path $IcarusPath 'Icarus\Content\Data\data.pak'
if (-not (Test-Path $pak)) {
    throw "No data.pak under '$IcarusPath'. Is that the Icarus root folder?"
}

$root = Split-Path -Parent $PSScriptRoot
$target = Join-Path $root 'game_tables'
$staging = Join-Path $env:TEMP "icarus_tables_$(Get-Date -Format yyyyMMddHHmmss)"
New-Item -ItemType Directory -Force $target | Out-Null
New-Item -ItemType Directory -Force $staging | Out-Null

foreach ($table in $tables) {
    # UnrealPak keeps the archive's folder structure, so extract then flatten.
    & $UnrealPak "-Filter=*$table.json" -Extract $pak $staging | Out-Null
}

$found = @()
Get-ChildItem $staging -Recurse -Filter *.json | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $target $_.Name) -Force
    $found += [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
}

Write-Host ''
foreach ($table in $tables) {
    $file = Join-Path $target "$table.json"
    if (Test-Path $file) {
        $kb = [math]::Round((Get-Item $file).Length / 1KB)
        Write-Host ("  {0,-22} {1,6} KB" -f $table, $kb)
    }
    else {
        Write-Warning "  $table was not found in the pak"
    }
}

Write-Host ''
Write-Host "Extracted to $target"
Write-Host 'Next: dart run tool/generate_tables.dart'
