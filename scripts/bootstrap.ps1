#requires -Version 7.0
<#
.SYNOPSIS
    RepoInsight one-shot bootstrap (PowerShell 7).

.DESCRIPTION
    - Verifies .env exists and contains a non-empty OPENAI_API_KEY
    - Verifies uv and pnpm are installed
    - Runs `uv sync` in backend/
    - Runs `pnpm install` in frontend/
    - Initializes the SQLite data directory
    Outputs colored status to the console.

.EXAMPLE
    pwsh ./scripts/bootstrap.ps1
#>

[CmdletBinding()]
param(
    [switch]$SkipFrontend,
    [switch]$SkipBackend
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

# -----------------------------------------------------------------------------
# Paths
# -----------------------------------------------------------------------------
$RootDir     = Split-Path -Parent $PSScriptRoot
$BackendDir  = Join-Path $RootDir 'backend'
$FrontendDir = Join-Path $RootDir 'frontend'
$EnvFile     = Join-Path $RootDir '.env'
$EnvExample  = Join-Path $RootDir '.env.example'
$DataDir     = Join-Path $BackendDir 'data'

# -----------------------------------------------------------------------------
# UI helpers
# -----------------------------------------------------------------------------
function Write-Step  { param([string]$Msg) Write-Host "==> $Msg" -ForegroundColor Cyan }
function Write-Ok    { param([string]$Msg) Write-Host "  [OK]   $Msg" -ForegroundColor Green }
function Write-Warn2 { param([string]$Msg) Write-Host "  [WARN] $Msg" -ForegroundColor Yellow }
function Write-Err2  { param([string]$Msg) Write-Host "  [FAIL] $Msg" -ForegroundColor Red }

function Test-Command {
    param([Parameter(Mandatory)][string]$Name)
    $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Get-DotEnvValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Key
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    foreach ($line in Get-Content -LiteralPath $Path) {
        $trim = $line.Trim()
        if ($trim -eq '' -or $trim.StartsWith('#')) { continue }
        $eq = $trim.IndexOf('=')
        if ($eq -lt 1) { continue }
        $k = $trim.Substring(0, $eq).Trim()
        if ($k -ne $Key) { continue }
        $v = $trim.Substring($eq + 1).Trim()
        if ($v.Length -ge 2) {
            $first = $v[0]; $last = $v[$v.Length - 1]
            if (($first -eq '"' -and $last -eq '"') -or ($first -eq "'" -and $last -eq "'")) {
                $v = $v.Substring(1, $v.Length - 2)
            }
        }
        return $v
    }
    return $null
}

# -----------------------------------------------------------------------------
# Banner
# -----------------------------------------------------------------------------
Write-Host ''
Write-Host '======================================' -ForegroundColor Magenta
Write-Host '  RepoInsight :: bootstrap'             -ForegroundColor Magenta
Write-Host '======================================' -ForegroundColor Magenta
Write-Host ''
Write-Host "Project root: $RootDir" -ForegroundColor DarkGray

# -----------------------------------------------------------------------------
# 1) .env check
# -----------------------------------------------------------------------------
Write-Step 'Checking .env'
if (-not (Test-Path -LiteralPath $EnvFile)) {
    Write-Err2 ".env not found at: $EnvFile"
    if (Test-Path -LiteralPath $EnvExample) {
        Write-Warn2 "Hint: copy from template -> Copy-Item '$EnvExample' '$EnvFile'"
    }
    exit 1
}
Write-Ok ".env found"

$apiKey = Get-DotEnvValue -Path $EnvFile -Key 'OPENAI_API_KEY'
if ([string]::IsNullOrWhiteSpace($apiKey) -or $apiKey -eq 'your-key-here' -or $apiKey -eq 'sk-xxx') {
    Write-Err2 'OPENAI_API_KEY is missing or empty in .env'
    Write-Warn2 'Edit .env and set OPENAI_API_KEY=sk-... before continuing.'
    exit 1
}
Write-Ok "OPENAI_API_KEY present (length=$($apiKey.Length))"

# -----------------------------------------------------------------------------
# 2) Toolchain checks
# -----------------------------------------------------------------------------
Write-Step 'Checking toolchain'
$missing = @()
if (-not $SkipBackend  -and -not (Test-Command 'uv'))   { $missing += 'uv' }
if (-not $SkipFrontend -and -not (Test-Command 'pnpm')) { $missing += 'pnpm' }

if ($missing.Count -gt 0) {
    Write-Err2 ("Missing required tools: " + ($missing -join ', '))
    if ($missing -contains 'uv')   { Write-Warn2 'Install uv:   winget install astral-sh.uv   |   pip install uv' }
    if ($missing -contains 'pnpm') { Write-Warn2 'Install pnpm: winget install pnpm.pnpm      |   npm i -g pnpm' }
    exit 1
}
if (-not $SkipBackend)  { Write-Ok ("uv   $(uv --version)") }
if (-not $SkipFrontend) { Write-Ok ("pnpm $(pnpm --version)") }

# -----------------------------------------------------------------------------
# 3) Backend: uv sync
# -----------------------------------------------------------------------------
if (-not $SkipBackend) {
    Write-Step 'Backend: uv sync'
    if (-not (Test-Path -LiteralPath (Join-Path $BackendDir 'pyproject.toml'))) {
        Write-Err2 "backend/pyproject.toml not found — backend skeleton not in place yet"
        exit 1
    }
    Push-Location $BackendDir
    try {
        uv sync
        if ($LASTEXITCODE -ne 0) { throw "uv sync failed (exit $LASTEXITCODE)" }
        Write-Ok 'Python dependencies installed'
    } finally {
        Pop-Location
    }

    Write-Step 'Backend: prepare data dir'
    if (-not (Test-Path -LiteralPath $DataDir)) {
        New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
    }
    Write-Ok "data dir ready: $DataDir"
}

# -----------------------------------------------------------------------------
# 4) Frontend: pnpm install
# -----------------------------------------------------------------------------
if (-not $SkipFrontend) {
    Write-Step 'Frontend: pnpm install'
    if (-not (Test-Path -LiteralPath (Join-Path $FrontendDir 'package.json'))) {
        Write-Err2 "frontend/package.json not found — frontend skeleton not in place yet"
        exit 1
    }
    Push-Location $FrontendDir
    try {
        pnpm install
        if ($LASTEXITCODE -ne 0) { throw "pnpm install failed (exit $LASTEXITCODE)" }
        Write-Ok 'Node dependencies installed'
    } finally {
        Pop-Location
    }
}

Write-Host ''
Write-Host '======================================' -ForegroundColor Green
Write-Host '  Bootstrap complete'                   -ForegroundColor Green
Write-Host '======================================' -ForegroundColor Green
Write-Host 'Next: pwsh ./scripts/dev.ps1' -ForegroundColor White
Write-Host ''
exit 0
