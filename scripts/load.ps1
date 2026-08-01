<#
.SYNOPSIS
    Port-forward the service and run k6 load against it.

.DESCRIPTION
    Opens a port-forward from localhost:8080 to the root Service (which selects
    both stable and canary pods), then runs the k6 scenario. Keep this running
    in its own window during canary-good / canary-bad so the analysis has
    real traffic to evaluate.
#>
$ErrorActionPreference = "Stop"
$root = Join-Path $PSScriptRoot ".."

Write-Host "== Port-forwarding svc/sre-demo-app -> localhost:8080 ==" -ForegroundColor Cyan
$pf = Start-Process -FilePath "kubectl" `
    -ArgumentList "-n","demo","port-forward","svc/sre-demo-app","8080:80" `
    -PassThru -NoNewWindow
Start-Sleep -Seconds 3

try {
    Write-Host "== Running k6 load (Ctrl+C to stop) ==" -ForegroundColor Cyan
    k6 run -e BASE_URL=http://localhost:8080 (Join-Path $root "load/k6-canary.js")
}
finally {
    Write-Host "`n== Stopping port-forward ==" -ForegroundColor DarkGray
    if ($pf -and -not $pf.HasExited) { Stop-Process -Id $pf.Id -Force }
}
