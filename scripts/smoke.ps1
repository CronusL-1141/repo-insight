#requires -Version 7.0
<#
.SYNOPSIS
    Smoke test for RepoInsight: backend /api/health and frontend root.

.DESCRIPTION
    - Hits  http://localhost:8000/api/health  (expects 200 with {"status":"ok"} or similar)
    - Hits  http://localhost:5173/            (expects 200 HTML)
    Total wall time bounded to ~30s.
    Exit 0 = PASS, exit 1 = FAIL.

.EXAMPLE
    pwsh ./scripts/smoke.ps1
    pwsh ./scripts/smoke.ps1 -BackendUrl http://localhost:8000 -FrontendUrl http://localhost:5173
#>

[CmdletBinding()]
param(
    [string]$BackendUrl  = 'http://localhost:8000',
    [string]$FrontendUrl = 'http://localhost:5173',
    [int]$TimeoutSeconds = 30
)

$ErrorActionPreference = 'Stop'

function Write-Step { param([string]$Msg) Write-Host "==> $Msg" -ForegroundColor Cyan }
function Write-Pass { param([string]$Msg) Write-Host "  PASS  $Msg" -ForegroundColor Green }
function Write-Fail { param([string]$Msg) Write-Host "  FAIL  $Msg" -ForegroundColor Red }

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$results  = [System.Collections.Generic.List[object]]::new()

function Invoke-Probe {
    param(
        [string]$Name,
        [string]$Url,
        [int]   $ExpectStatus = 200,
        [int]   $TimeoutSec   = 5
    )
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $resp = Invoke-WebRequest -Uri $Url -Method Get -TimeoutSec $TimeoutSec -SkipHttpErrorCheck
        $sw.Stop()
        $ok = ($resp.StatusCode -eq $ExpectStatus)
        return [pscustomobject]@{
            Name    = $Name
            Url     = $Url
            Ok      = $ok
            Status  = $resp.StatusCode
            Ms      = [int]$sw.ElapsedMilliseconds
            Snippet = (($resp.Content | Out-String).Trim() -replace '\s+', ' ').Substring(0, [Math]::Min(120, $resp.Content.Length))
            Error   = $null
        }
    } catch {
        return [pscustomobject]@{
            Name    = $Name
            Url     = $Url
            Ok      = $false
            Status  = $null
            Ms      = $null
            Snippet = $null
            Error   = $_.Exception.Message
        }
    }
}

function Wait-Probe {
    param(
        [string]$Name,
        [string]$Url,
        [datetime]$Deadline
    )
    while ((Get-Date) -lt $Deadline) {
        $r = Invoke-Probe -Name $Name -Url $Url
        if ($r.Ok) { return $r }
        Start-Sleep -Milliseconds 800
    }
    return (Invoke-Probe -Name $Name -Url $Url)
}

Write-Host ''
Write-Host '======================================' -ForegroundColor Magenta
Write-Host '  RepoInsight :: smoke test'            -ForegroundColor Magenta
Write-Host '======================================' -ForegroundColor Magenta
Write-Host ''

Write-Step "Probing backend  $BackendUrl/api/health"
$backend = Wait-Probe -Name 'backend' -Url "$BackendUrl/api/health" -Deadline $deadline
$results.Add($backend)

Write-Step "Probing frontend $FrontendUrl/"
$frontend = Wait-Probe -Name 'frontend' -Url "$FrontendUrl/" -Deadline $deadline
$results.Add($frontend)

Write-Host ''
Write-Host '--- Results ---' -ForegroundColor White
foreach ($r in $results) {
    if ($r.Ok) {
        Write-Pass ("{0,-9} {1} ({2} in {3}ms)" -f $r.Name, $r.Url, $r.Status, $r.Ms)
        if ($r.Snippet) {
            Write-Host ("           body: {0}" -f $r.Snippet) -ForegroundColor DarkGray
        }
    } else {
        if ($r.Error) {
            Write-Fail ("{0,-9} {1}  ERROR: {2}" -f $r.Name, $r.Url, $r.Error)
        } else {
            Write-Fail ("{0,-9} {1}  HTTP {2}" -f $r.Name, $r.Url, $r.Status)
        }
    }
}
Write-Host ''

$failed = @($results | Where-Object { -not $_.Ok })
if ($failed.Count -eq 0) {
    Write-Host 'SMOKE: PASS' -ForegroundColor Green
    exit 0
} else {
    Write-Host ("SMOKE: FAIL ({0} probe(s) failed)" -f $failed.Count) -ForegroundColor Red
    Write-Host 'Hint: ensure both servers are up — pwsh ./scripts/dev.ps1' -ForegroundColor Yellow
    exit 1
}
