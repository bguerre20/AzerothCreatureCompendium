[CmdletBinding()]
param(
    [switch]$SaveReport
)

$ErrorActionPreference = "Stop"
$RepoRoot = $PSScriptRoot
$LuacheckVersion = "1.2.0"

function Resolve-Luacheck {
    $cmd = Get-Command luacheck -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\luacheck\luacheck.exe"),
        (Join-Path $RepoRoot ".tools\luacheck.exe"),
        (Join-Path $env:USERPROFILE "scoop\shims\luacheck.exe"),
        (Join-Path $env:ProgramData "chocolatey\bin\luacheck.exe")
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) {
            return $candidate
        }
    }

    $toolsDir = Join-Path $RepoRoot ".tools"
    if (-not (Test-Path $toolsDir)) {
        New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    }
    $localExe = Join-Path $toolsDir "luacheck.exe"
    $downloadUrl = "https://github.com/lunarmodules/luacheck/releases/download/v$LuacheckVersion/luacheck.exe"
    Write-Host "Downloading luacheck v$LuacheckVersion into .tools..."
    Invoke-WebRequest -Uri $downloadUrl -OutFile $localExe -UseBasicParsing
    return $localExe
}

$luacheckExe = Resolve-Luacheck
$configPath = Join-Path $RepoRoot ".luacheckrc"
$argsList = @(".", "--config", $configPath)

Push-Location $RepoRoot
try {
    if ($SaveReport) {
        $reportPath = Join-Path $RepoRoot "lint-report.txt"
        & $luacheckExe @argsList | Tee-Object -FilePath $reportPath
    } else {
        & $luacheckExe @argsList
    }
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
