<#
.SYNOPSIS
    Installs the free CLI tools this project needs, then verifies them.

.DESCRIPTION
    You already have: docker, kubectl, git.
    This installs:      kind, helm, k6, and the Argo Rollouts kubectl plugin.

    Everything here is free / open source. Nothing needs a paid license.
    Run this in a normal PowerShell window (winget will prompt for elevation
    only if a package requires it).

.NOTES
    Re-running is safe: winget skips anything already installed, and the
    Argo Rollouts plugin download overwrites the same file.
#>

$ErrorActionPreference = "Stop"

function Test-Tool($name) {
    return [bool](Get-Command $name -ErrorAction SilentlyContinue)
}

Write-Host "== SRE Progressive Delivery :: tool installer ==" -ForegroundColor Cyan

# --- winget-managed tools -------------------------------------------------
$wingetPkgs = @(
    @{ Id = "Kubernetes.kind"; Cmd = "kind" },
    @{ Id = "Helm.Helm";       Cmd = "helm" },
    @{ Id = "GrafanaLabs.k6";  Cmd = "k6"   }
)

foreach ($p in $wingetPkgs) {
    if (Test-Tool $p.Cmd) {
        Write-Host ("[skip] {0} already installed" -f $p.Cmd) -ForegroundColor DarkGray
    } else {
        Write-Host ("[install] {0} via winget ({1})" -f $p.Cmd, $p.Id) -ForegroundColor Yellow
        winget install --id $p.Id --exact --accept-package-agreements --accept-source-agreements
    }
}

# --- Argo Rollouts kubectl plugin (direct binary) -------------------------
# The plugin gives us `kubectl argo rollouts ...` to drive/observe rollouts.
$rolloutsCmd = "kubectl-argo-rollouts"
if (Test-Tool $rolloutsCmd) {
    Write-Host "[skip] kubectl-argo-rollouts already installed" -ForegroundColor DarkGray
} else {
    $destDir = Join-Path $env:USERPROFILE ".local\bin"
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    $dest = Join-Path $destDir "kubectl-argo-rollouts.exe"
    $url  = "https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-windows-amd64"
    Write-Host "[install] kubectl-argo-rollouts plugin -> $dest" -ForegroundColor Yellow
    Invoke-WebRequest -Uri $url -OutFile $dest

    # Make sure the dir is on PATH for future sessions.
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($userPath -notlike "*$destDir*") {
        [Environment]::SetEnvironmentVariable("Path", "$userPath;$destDir", "User")
        Write-Host "[path] added $destDir to your user PATH (restart shell to pick it up)" -ForegroundColor Yellow
    }
    $env:Path = "$env:Path;$destDir"
}

# --- Verify everything ----------------------------------------------------
Write-Host "`n== Verification ==" -ForegroundColor Cyan
$allGood = $true
foreach ($t in @("docker","kubectl","kind","helm","k6","kubectl-argo-rollouts","git")) {
    if (Test-Tool $t) {
        Write-Host ("  [ok]  {0}" -f $t) -ForegroundColor Green
    } else {
        Write-Host ("  [!!]  {0} NOT found" -f $t) -ForegroundColor Red
        $allGood = $false
    }
}

if ($allGood) {
    Write-Host "`nAll tools present. Next: run 'make up' (or scripts/up.ps1)." -ForegroundColor Green
} else {
    Write-Host "`nSome tools are missing. Re-run this script or install them manually." -ForegroundColor Red
    Write-Host "If a tool was just installed, open a NEW PowerShell window so PATH refreshes." -ForegroundColor Yellow
}
