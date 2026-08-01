<#
.SYNOPSIS
    Deploy a HEALTHY v2 canary and watch it get promoted automatically.

.DESCRIPTION
    We change the Rollout's pod template to v2 with ERROR_RATE=0 (healthy).
    Argo Rollouts:
      - creates a canary ReplicaSet at 20% weight
      - runs the SLO analysis against Prometheus (success >= 95%, p95 <= 0.5s)
      - since the canary is healthy, each step passes and it steps up to 100%.

    Keep load running in another window (scripts/load.ps1) so the analysis has
    real traffic to judge.
#>
$ErrorActionPreference = "Stop"
$root = Join-Path $PSScriptRoot ".."

Write-Host "== Deploying HEALTHY v2 canary ==" -ForegroundColor Cyan

# The image is the SAME (behaviour is env-driven), so changing the env vars is
# what changes the pod template — and any pod-template change is what triggers
# Argo Rollouts to start a new canary. Here: identify as v2.0.0, zero injected
# errors/latency = a healthy release.
#
# Uses a JSON PATCH replacing only the env array (see canary-bad.ps1 for why a
# merge patch would break the container spec).
kubectl -n demo patch rollout sre-demo-app --type json --patch-file (Join-Path $root "deploy/patch-v2-good.json")

Write-Host "`n== Watching the rollout (expect progressive promotion to 100%) ==" -ForegroundColor Cyan
kubectl argo rollouts -n demo get rollout sre-demo-app --watch
