<#
.SYNOPSIS
    THE MONEY SHOT — deploy a BROKEN v2 canary and watch it auto-roll-back.

.DESCRIPTION
    We change the Rollout's pod template to a v2 that fails 40% of /work
    requests (ERROR_RATE=0.4). Argo Rollouts:
      - creates a canary ReplicaSet at 20% weight
      - runs the SLO analysis against Prometheus
      - the canary's success rate collapses below 95%
      - after `failureLimit` bad readings the AnalysisRun FAILS
      - the Rollout ABORTS and shifts all traffic back to stable v1

    No human intervention. Record this run for the README GIF.

    Keep load running in another window (scripts/load.ps1) so there is real
    traffic for the analysis to judge — WITHOUT traffic the canary looks "fine"
    because zero requests means zero errors.
#>
$ErrorActionPreference = "Stop"
$root = Join-Path $PSScriptRoot ".."

Write-Host "== Deploying BROKEN v2 canary (ERROR_RATE=0.4) ==" -ForegroundColor Red

# Same image, but env knobs make it return 500s on 40% of /work calls.
#
# IMPORTANT: we use a JSON PATCH (RFC 6902) that replaces ONLY the env array,
# via --patch-file. A JSON *merge* patch would treat the containers list as one
# atomic value and blank out image/ports/probes -> "spec.template.spec.
# containers[0].image: Required value". The patch file is UTF-8 without BOM;
# kubectl rejects a BOM.
kubectl -n demo patch rollout sre-demo-app --type json --patch-file (Join-Path $root "deploy/patch-v2-bad.json")

Write-Host "`n== Watching the rollout (expect ABORT + rollback to stable) ==" -ForegroundColor Yellow
Write-Host "The canary holds at 20% while the inline SLO analysis runs (~60s warmup"
Write-Host "then measurements). Look for: AnalysisRun 'Failed', status 'Degraded',"
Write-Host "SetWeight back to 0, canary ScaledDown.`n"
kubectl argo rollouts -n demo get rollout sre-demo-app --watch
