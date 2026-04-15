#requires -Version 7.0
<#
.SYNOPSIS
    Gracefully stop RepoInsight backend (8000) and frontend (5173).

.DESCRIPTION
    Strategy:
      1) Stop any matching Start-Job background jobs by name
      2) Find processes listening on ports 8000 / 5173 via Get-NetTCPConnection
      3) First send a polite Stop-Process; if still alive after 5s, force kill

.EXAMPLE
    pwsh ./scripts/stop.ps1
    pwsh ./scripts/stop.ps1 -Force
#>

[CmdletBinding()]
param(
    [int[]]$Ports = @(8000, 5173),
    [switch]$Force
)

$ErrorActionPreference = 'Continue'

function Write-Step { param([string]$Msg) Write-Host "==> $Msg" -ForegroundColor Cyan }
function Write-Ok   { param([string]$Msg) Write-Host "  [OK]   $Msg" -ForegroundColor Green }
function Write-Warn2{ param([string]$Msg) Write-Host "  [WARN] $Msg" -ForegroundColor Yellow }

Write-Host ''
Write-Host '======================================' -ForegroundColor Magenta
Write-Host '  RepoInsight :: stop'                  -ForegroundColor Magenta
Write-Host '======================================' -ForegroundColor Magenta
Write-Host ''

# ---------------------------------------------------------------------------
# 1) Stop background jobs spawned by dev.ps1 -NoWindow
# ---------------------------------------------------------------------------
Write-Step 'Stopping background jobs (if any)'
$jobNames = @('repo-insight-backend', 'repo-insight-frontend')
foreach ($name in $jobNames) {
    $jobs = Get-Job -Name $name -ErrorAction SilentlyContinue
    if ($jobs) {
        $jobs | Stop-Job -ErrorAction SilentlyContinue
        $jobs | Remove-Job -Force -ErrorAction SilentlyContinue
        Write-Ok "Removed job: $name"
    }
}

# ---------------------------------------------------------------------------
# 2) Resolve PIDs by listening port
# ---------------------------------------------------------------------------
Write-Step ("Scanning ports: " + ($Ports -join ', '))
$pidSet = @{}

foreach ($p in $Ports) {
    try {
        $conns = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction Stop
        foreach ($c in $conns) {
            if ($c.OwningProcess -and $c.OwningProcess -ne 0) {
                $pidSet[[int]$c.OwningProcess] = $p
            }
        }
    } catch {
        Write-Warn2 "Port $p : not listening"
    }
}

if ($pidSet.Count -eq 0) {
    Write-Ok 'No listening processes found — nothing to stop.'
    exit 0
}

# ---------------------------------------------------------------------------
# 3) Polite stop, then force after grace period
# ---------------------------------------------------------------------------
Write-Step 'Sending stop signal'
foreach ($procId in $pidSet.Keys) {
    $port = $pidSet[$procId]
    try {
        $proc = Get-Process -Id $procId -ErrorAction Stop
        Write-Host ("    -> PID {0,-6} ({1}) on :{2}" -f $procId, $proc.ProcessName, $port) -ForegroundColor DarkGray
        if ($Force) {
            Stop-Process -Id $procId -Force -ErrorAction Stop
        } else {
            Stop-Process -Id $procId -ErrorAction Stop
        }
    } catch {
        Write-Warn2 "PID $procId : $_"
    }
}

if (-not $Force) {
    Start-Sleep -Seconds 5
    Write-Step 'Verifying termination'
    foreach ($procId in $pidSet.Keys) {
        $still = Get-Process -Id $procId -ErrorAction SilentlyContinue
        if ($still) {
            Write-Warn2 "PID $procId still alive — force killing"
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Ok 'Stop complete.'
exit 0
