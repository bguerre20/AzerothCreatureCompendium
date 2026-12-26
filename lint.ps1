[CmdletBinding()]
param(
    [string]$Path = "",
    [switch]$SaveReport,
    [switch]$SkipHygiene
)

$ErrorActionPreference = "Stop"
$TargetRoot = if ($Path) { $Path } elseif ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$RepoRoot = (Resolve-Path -LiteralPath $TargetRoot).Path
$LuacheckVersion = "1.2.0"

function Resolve-Luacheck {
    $cmd = Get-Command luacheck -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $sharedExe = Join-Path $env:LOCALAPPDATA "Programs\luacheck\luacheck.exe"
    $candidates = @(
        $sharedExe,
        (Join-Path $RepoRoot ".tools\luacheck.exe"),
        (Join-Path $PSScriptRoot ".tools\luacheck.exe"),
        (Join-Path $env:USERPROFILE "scoop\shims\luacheck.exe"),
        (Join-Path $env:ProgramData "chocolatey\bin\luacheck.exe")
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }

    $targetExe = $sharedExe
    $targetDir = Split-Path -Path $targetExe -Parent
    try {
        if (-not (Test-Path -LiteralPath $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        }
    } catch {
        $targetDir = Join-Path $RepoRoot ".tools"
        if (-not (Test-Path -LiteralPath $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        }
        $targetExe = Join-Path $targetDir "luacheck.exe"
    }

    $downloadUrl = "https://github.com/lunarmodules/luacheck/releases/download/v$LuacheckVersion/luacheck.exe"
    Write-Host "Downloading luacheck v$LuacheckVersion to $targetExe..."
    Invoke-WebRequest -Uri $downloadUrl -OutFile $targetExe -UseBasicParsing
    return $targetExe
}

function Remove-LuaComments {
    param([string]$Content)
    $noBlock = [regex]::Replace($Content, '(?s)--\[(=*)\[.*?\]\1\]', {
        param($m)
        ($m.Value -replace '[^\r\n]', ' ')
    })
    return [regex]::Replace($noBlock, '--[^\r\n]*', '')
}

function Invoke-HygieneChecks {
    param([string]$Root)

    $findings = [System.Collections.Generic.List[string]]::new()
    $tocFiles = @(Get-ChildItem -LiteralPath $Root -Filter "*.toc" -File)
    if ($tocFiles.Count -eq 0) {
        $findings.Add("[H000] No .toc file found in $Root")
        return $findings
    }

    $tocLuaSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $tocOrderedLua = [System.Collections.Generic.List[string]]::new()

    foreach ($toc in $tocFiles) {
        foreach ($rawLine in (Get-Content -LiteralPath $toc.FullName)) {
            $trimmed = $rawLine.Trim()
            if (-not $trimmed -or $trimmed.StartsWith("#")) { continue }
            $normRel = ($trimmed -replace '/', '\').TrimStart('\')
            if ($normRel.EndsWith(".lua", [System.StringComparison]::OrdinalIgnoreCase)) {
                $fullCandidate = Join-Path $Root $normRel
                if (-not (Test-Path -LiteralPath $fullCandidate)) {
                    $findings.Add("[H001] $($toc.Name): missing Lua file referenced in .toc -> $normRel")
                } elseif ($tocLuaSet.Add($fullCandidate)) {
                    $tocOrderedLua.Add($fullCandidate)
                }
            }
        }
    }

    # H002: Orphan .lua files not listed in .toc (excluding Libs/ and .tools/)
    $allRepoLua = Get-ChildItem -LiteralPath $Root -Recurse -Filter "*.lua" -File | Where-Object {
        $rel = $_.FullName.Substring($Root.Length).TrimStart('\')
        $rel -notmatch '^(Libs|\.tools|\.git)\\'
    }
    foreach ($file in $allRepoLua) {
        if (-not $tocLuaSet.Contains($file.FullName)) {
            $rel = $file.FullName.Substring($Root.Length).TrimStart('\')
            $findings.Add("[H002] ${rel}:1: orphan Lua file is not listed in .toc")
        }
    }

    # Parse TOC-loaded Lua files
    $strippedByFile = @{}
    $relByFile = @{}
    $combinedStripped = [System.Text.StringBuilder]::new()
    $nsVarsByFile = @{}

    foreach ($fullPath in $tocOrderedLua) {
        $rel = $fullPath.Substring($Root.Length).TrimStart('\')
        $relByFile[$fullPath] = $rel
        $raw = [System.IO.File]::ReadAllText($fullPath)
        $stripped = Remove-LuaComments -Content $raw
        $lines = $stripped -split "\r?\n"
        $strippedByFile[$fullPath] = $lines
        [void]$combinedStripped.AppendLine($stripped)

        $nsVars = [System.Collections.Generic.List[string]]::new()
        $nsVars.Add("addon")
        foreach ($line in $lines) {
            if ($line -match '^\s*local\s+([A-Za-z_][A-Za-z0-9_]*)\s*,\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*\.\.\.\s*$') {
                $varName = $Matches[2]
                if ($varName -ne "_" -and -not $nsVars.Contains($varName)) {
                    $nsVars.Add($varName)
                }
            }
        }
        $nsVarsByFile[$fullPath] = $nsVars
    }

    # Include non-library .xml files (e.g., Bindings.xml, frame XML scripts) in H003 caller corpus
    $xmlFiles = Get-ChildItem -LiteralPath $Root -Recurse -Filter "*.xml" -File | Where-Object {
        $rel = $_.FullName.Substring($Root.Length).TrimStart('\')
        $rel -notmatch '^(Libs|\.tools|\.git)\\'
    }
    foreach ($xf in $xmlFiles) {
        $xmlRaw = [System.IO.File]::ReadAllText($xf.FullName)
        $xmlStripped = [regex]::Replace($xmlRaw, '(?s)<!--.*?-->', ' ')
        [void]$combinedStripped.AppendLine($xmlStripped)
    }

    $corpus = $combinedStripped.ToString()
    $funcDefs = [System.Collections.Generic.List[object]]::new()
    $fieldAssigns = [System.Collections.Generic.List[object]]::new()
    $funcFirstSeen = @{}
    $alwaysDefinedFuncs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

    foreach ($fullPath in $tocOrderedLua) {
        $rel = $relByFile[$fullPath]
        $lines = $strippedByFile[$fullPath]
        $nsPattern = ($nsVarsByFile[$fullPath] | ForEach-Object { [regex]::Escape($_) }) -join '|'

        for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            $lineNo = $i + 1

            $fnName = $null
            if ($line -match "^\s*function\s+(?:$nsPattern)[\.:]([A-Za-z_][A-Za-z0-9_]*)\s*\(") {
                $fnName = $Matches[1]
            } elseif ($line -match "^\s*(?:$nsPattern)\.([A-Za-z_][A-Za-z0-9_]*)\s*=\s*function\s*\(") {
                $fnName = $Matches[1]
            }

            if ($fnName) {
                $isTopLevel = ($line -match '^(?:function|\S)')
                $rec = [pscustomobject]@{
                    Name     = $fnName
                    File     = $rel
                    Line     = $lineNo
                    TopLevel = $isTopLevel
                }
                $funcDefs.Add($rec)
                if ($isTopLevel) {
                    [void]$alwaysDefinedFuncs.Add($fnName)
                    if ($funcFirstSeen.ContainsKey($fnName)) {
                        $prev = $funcFirstSeen[$fnName]
                        $findings.Add("[H004] ${rel}:${lineNo}: duplicate top-level definition of addon.$fnName (first defined at $($prev.File):$($prev.Line))")
                    } else {
                        $funcFirstSeen[$fnName] = $rec
                    }
                }
                continue
            }

            if ($line -match "^(?:$nsPattern)\.([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)$") {
                $fieldName = $Matches[1]
                $rhs = $Matches[2].Trim()
                if ($rhs -ne "nil") {
                    $fieldAssigns.Add([pscustomobject]@{
                        Name = $fieldName
                        File = $rel
                        Line = $lineNo
                    })
                }
            }
        }
    }

    # H003: Unused addon.* functions and top-level addon.* fields
    foreach ($fn in $funcDefs) {
        $pattern = "(?<![A-Za-z0-9_])$([regex]::Escape($fn.Name))(?![A-Za-z0-9_])"
        $refCount = ([regex]::Matches($corpus, $pattern)).Count
        if ($refCount -le 1) {
            $findings.Add("[H003] $($fn.File):$($fn.Line): unused addon function '$($fn.Name)' (0 callers found)")
        }
    }

    $checkedFields = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($fld in $fieldAssigns) {
        if (-not $checkedFields.Add($fld.Name)) { continue }
        if ($alwaysDefinedFuncs.Contains($fld.Name)) { continue }
        $pattern = "(?<![A-Za-z0-9_])$([regex]::Escape($fld.Name))(?![A-Za-z0-9_])"
        $refCount = ([regex]::Matches($corpus, $pattern)).Count
        if ($refCount -le 1) {
            $findings.Add("[H003] $($fld.File):$($fld.Line): unused top-level addon field 'addon.$($fld.Name)' (never read)")
        }
    }

    # H005: Redundant `if self.Func then` / `if addon.Func then` guards on always-defined addon functions
    foreach ($fullPath in $tocOrderedLua) {
        $rel = $relByFile[$fullPath]
        $lines = $strippedByFile[$fullPath]
        $nsPattern = (($nsVarsByFile[$fullPath] + @("self")) | Select-Object -Unique | ForEach-Object { [regex]::Escape($_) }) -join '|'

        for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            foreach ($m in [regex]::Matches($line, "\b(?:if|elseif|and)\s+(?:not\s+)?(?:$nsPattern)\.([A-Za-z_][A-Za-z0-9_]*)\b(?!\s*[\(\[=<>~])")) {
                $prop = $m.Groups[1].Value
                if ($alwaysDefinedFuncs.Contains($prop)) {
                    $findings.Add("[H005] ${rel}:$($i + 1): redundant existence guard on always-loaded addon function '$prop'")
                }
            }
        }
    }

    # H006: Hardcoded local filesystem paths in repo text files
    $textFiles = Get-ChildItem -LiteralPath $Root -Recurse -Include *.lua, *.toc, *.md, *.ps1, *.yml, *.yaml -File | Where-Object {
        $rel = $_.FullName.Substring($Root.Length).TrimStart('\')
        $rel -notmatch '^(Libs|\.tools|\.git)\\' -and $_.Name -ne 'lint-report.txt'
    }
    $pathRegex = [regex]'(?i)(?:file:/{3}|[A-Z]:\\Users\\|/Users/[A-Za-z0-9._-]+/|/home/[A-Za-z0-9._-]+/)'
    foreach ($tf in $textFiles) {
        if ($tf.Name -eq 'lint.ps1') { continue }
        $rel = $tf.FullName.Substring($Root.Length).TrimStart('\')
        $tfLines = Get-Content -LiteralPath $tf.FullName
        for ($i = 0; $i -lt $tfLines.Count; $i++) {
            if ($pathRegex.IsMatch($tfLines[$i])) {
                $findings.Add("[H006] ${rel}:$($i + 1): hardcoded local filesystem path detected")
            }
        }
    }

    return $findings
}

$luacheckExe = Resolve-Luacheck
$configPath = Join-Path $RepoRoot ".luacheckrc"
$argsList = @(".")
if (Test-Path -LiteralPath $configPath) {
    $argsList += @("--config", $configPath)
}

$outputLines = [System.Collections.Generic.List[string]]::new()
$exitCode = 0

Push-Location $RepoRoot
try {
    $lcOut = & $luacheckExe @argsList 2>&1
    $lcExit = $LASTEXITCODE
    foreach ($line in $lcOut) {
        $text = [string]$line
        Write-Host $text
        $outputLines.Add($text)
    }
    if ($lcExit -ne 0) {
        $exitCode = $lcExit
    }

    if (-not $SkipHygiene) {
        $hygieneFindings = Invoke-HygieneChecks -Root $RepoRoot
        if ($hygieneFindings.Count -gt 0) {
            Write-Host ""
            $header = "Hygiene check failed ($($hygieneFindings.Count) issue(s)):"
            Write-Host $header -ForegroundColor Red
            $outputLines.Add("")
            $outputLines.Add($header)
            foreach ($item in $hygieneFindings) {
                Write-Host "  $item" -ForegroundColor Yellow
                $outputLines.Add("  $item")
            }
            if ($exitCode -eq 0) {
                $exitCode = 1
            }
        } else {
            $okMsg = "Hygiene check: 0 issues (TOC parity, dead addon.* symbols, duplicate defs, redundant guards, local paths)"
            Write-Host $okMsg
            $outputLines.Add($okMsg)
        }
    }

    if ($SaveReport) {
        $reportPath = Join-Path $RepoRoot "lint-report.txt"
        $outputLines | Set-Content -LiteralPath $reportPath -Encoding UTF8
    }

    exit $exitCode
} finally {
    Pop-Location
}
