[CmdletBinding()]
param(
    [string]$Flavor = "",
    [string]$TargetDir = "",
    [switch]$SkipLint,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$RepoRoot = $PSScriptRoot
$TocFile = Get-ChildItem -Path $RepoRoot -Filter "*.toc" | Select-Object -First 1
if (-not $TocFile) {
    throw "No .toc file found in $RepoRoot"
}
$AddonName = [System.IO.Path]::GetFileNameWithoutExtension($TocFile.Name)

if (-not $SkipLint) {
    $lintScript = Join-Path $RepoRoot "lint.ps1"
    if (Test-Path $lintScript) {
        & powershell -ExecutionPolicy Bypass -File $lintScript
        if ($LASTEXITCODE -ne 0) {
            throw "lint.ps1 failed with exit code $LASTEXITCODE. Aborting deploy."
        }
    }
}

function Resolve-WoWAddOnsRoot {
    param([string]$RequestedFlavor)

    if ($env:WOW_ADDONS_DIR -and (Test-Path $env:WOW_ADDONS_DIR)) {
        return $env:WOW_ADDONS_DIR
    }

    $wowBases = @(
        (Join-Path ${env:ProgramFiles(x86)} "World of Warcraft"),
        (Join-Path $env:ProgramFiles "World of Warcraft")
    ) | Where-Object { $_ -and (Test-Path $_) }

    $flavorOrder = @("_forever_", "_classic_forever_", "_classic_era_", "_classic_beta_", "_anniversary_")
    if ($RequestedFlavor) {
        $flavorOrder = @($RequestedFlavor)
    }

    foreach ($wowBase in $wowBases) {
        foreach ($dirName in $flavorOrder) {
            $candidate = Join-Path $wowBase "$dirName\Interface\AddOns"
            if (Test-Path $candidate) {
                return $candidate
            }
        }
    }

    throw "Could not find a WoW AddOns directory. Set WOW_ADDONS_DIR or pass -TargetDir."
}

if (-not $TargetDir) {
    $addOnsRoot = Resolve-WoWAddOnsRoot -RequestedFlavor $Flavor
    $TargetDir = Join-Path $addOnsRoot $AddonName
}

$runtimeRelPaths = [System.Collections.Generic.List[string]]::new()
$runtimeRelPaths.Add($TocFile.Name)

foreach ($line in (Get-Content -Path $TocFile.FullName)) {
    $trimmed = $line.Trim()
    if (-not $trimmed -or $trimmed.StartsWith("#")) {
        continue
    }
    $rel = $trimmed -replace "/", "\"
    if (Test-Path (Join-Path $RepoRoot $rel)) {
        $runtimeRelPaths.Add($rel)
    }
}

foreach ($assetDir in @("Media", "Libs")) {
    $fullAssetDir = Join-Path $RepoRoot $assetDir
    if (Test-Path $fullAssetDir) {
        foreach ($file in (Get-ChildItem -Path $fullAssetDir -Recurse -File)) {
            $rel = $file.FullName.Substring($RepoRoot.Length).TrimStart("\")
            if (-not $runtimeRelPaths.Contains($rel)) {
                $runtimeRelPaths.Add($rel)
            }
        }
    }
}

if ($DryRun) {
    Write-Host "[DryRun] Target: $TargetDir"
    $runtimeRelPaths | ForEach-Object { Write-Host "  $_" }
    exit 0
}

if (Test-Path $TargetDir) {
    Get-ChildItem -Path $TargetDir -Recurse -Include *.lua, *.toc -File | Remove-Item -Force
} else {
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
}

foreach ($rel in $runtimeRelPaths) {
    $src = Join-Path $RepoRoot $rel
    $dst = Join-Path $TargetDir $rel
    $dstParent = Split-Path -Path $dst -Parent
    if (-not (Test-Path $dstParent)) {
        New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
    }
    Copy-Item -Path $src -Destination $dst -Force
}

Write-Host "Deployed $($runtimeRelPaths.Count) files for $AddonName to $TargetDir"
