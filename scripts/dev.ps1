#requires -Version 7.0
<#
.SYNOPSIS
    Start backend + frontend dev servers concurrently (PowerShell 7).

.DESCRIPTION
    Spawns two child processes in new windows so each keeps its own stdout
    and Ctrl+C semantics:
      - Backend : uv run uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
      - Frontend: pnpm dev   (Vite default port 5173)

    Use scripts/stop.ps1 to gracefully terminate both.

.PARAMETER NoWindow
    Run children in the current console using Start-Job (no new windows).

.EXAMPLE
    pwsh ./scripts/dev.ps1
    pwsh ./scripts/dev.ps1 -NoWindow
#>

[CmdletBinding()]
param(
    [switch]$NoWindow
)

$ErrorActionPreference = 'Stop'

$RootDir     = Split-Path -Parent $PSScriptRoot
$BackendDir  = Join-Path $RootDir 'backend'
$FrontendDir = Join-Path $RootDir 'frontend'

function Write-Step { param([string]$Msg) Write-Host "==> $Msg" -ForegroundColor Cyan }
function Write-Ok   { param([string]$Msg) Write-Host "  [OK] $Msg" -ForegroundColor Green }
function Write-Err2 { param([string]$Msg) Write-Host "  [FAIL] $Msg" -ForegroundColor Red }

# Sanity checks
if (-not (Test-Path -LiteralPath (Join-Path $BackendDir 'pyproject.toml'))) {
    Write-Err2 'backend/pyproject.toml missing — run scripts/bootstrap.ps1 first.'
    exit 1
}
if (-not (Test-Path -LiteralPath (Join-Path $FrontendDir 'package.json'))) {
    Write-Err2 'frontend/package.json missing — run scripts/bootstrap.ps1 first.'
    exit 1
}

$BackendCmd  = 'uv run uvicorn app.main:app --reload --host 0.0.0.0 --port 8000'
$FrontendCmd = 'pnpm dev --host 0.0.0.0 --port 5173'

Write-Host ''
Write-Host '======================================' -ForegroundColor Magenta
Write-Host '  RepoInsight :: dev'                   -ForegroundColor Magenta
Write-Host '======================================' -ForegroundColor Magenta
Write-Host ''

if ($NoWindow) {
    Write-Step 'Starting backend (Start-Job)'
    $backendJob = Start-Job -Name 'repo-insight-backend' -ScriptBlock {
        param($dir, $cmd)
        Set-Location $dir
        pwsh -NoLogo -NoProfile -Command $cmd
    } -ArgumentList $BackendDir, $BackendCmd

    Write-Step 'Starting frontend (Start-Job)'
    $frontendJob = Start-Job -Name 'repo-insight-frontend' -ScriptBlock {
        param($dir, $cmd)
        Set-Location $dir
        pwsh -NoLogo -NoProfile -Command $cmd
    } -ArgumentList $FrontendDir, $FrontendCmd

    Write-Ok "Backend job  id=$($backendJob.Id)"
    Write-Ok "Frontend job id=$($frontendJob.Id)"
    Write-Host ''
    Write-Host 'Tail logs with:'           -ForegroundColor White
    Write-Host '  Receive-Job -Id <id> -Keep -Wait' -ForegroundColor DarkGray
    Write-Host 'Stop with: pwsh ./scripts/stop.ps1' -ForegroundColor White
}
else {
    Write-Step 'Spawning backend window'
    $backendArgs = @(
        '-NoLogo','-NoExit','-NoProfile',
        '-Command',
        "Set-Location -LiteralPath '$BackendDir'; Write-Host 'RepoInsight backend' -ForegroundColor Cyan; $BackendCmd"
    )
    $backendProc = Start-Process -FilePath 'pwsh' -ArgumentList $backendArgs -PassThru -WindowStyle Normal

    Write-Step 'Spawning frontend window'
    $frontendArgs = @(
        '-NoLogo','-NoExit','-NoProfile',
        '-Command',
        "Set-Location -LiteralPath '$FrontendDir'; Write-Host 'RepoInsight frontend' -ForegroundColor Cyan; $FrontendCmd"
    )
    $frontendProc = Start-Process -FilePath 'pwsh' -ArgumentList $frontendArgs -PassThru -WindowStyle Normal

    Write-Ok "Backend  PID = $($backendProc.Id)"
    Write-Ok "Frontend PID = $($frontendProc.Id)"
}

Start-Sleep -Seconds 1

Write-Host ''
Write-Host '--------------------------------------' -ForegroundColor DarkGray
Write-Host '  Backend  :  http://localhost:8000'    -ForegroundColor White
Write-Host '  API docs :  http://localhost:8000/docs' -ForegroundColor White
Write-Host '  Frontend :  http://localhost:5173'    -ForegroundColor White
Write-Host '--------------------------------------' -ForegroundColor DarkGray
Write-Host 'Stop:  pwsh ./scripts/stop.ps1'         -ForegroundColor Yellow
Write-Host 'Smoke: pwsh ./scripts/smoke.ps1'        -ForegroundColor Yellow
Write-Host ''
exit 0
