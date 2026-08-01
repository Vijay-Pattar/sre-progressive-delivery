<#
.SYNOPSIS
    Install the Argo Rollouts controller into the cluster.

.DESCRIPTION
    The controller is what actually executes Rollout objects: it manages the
    stable/canary ReplicaSets, shifts weight between steps, launches AnalysisRuns
    against Prometheus, and aborts+reverts on failure.

    This installs the upstream manifests into the `argo-rollouts` namespace.
    The kubectl plugin (installed by install-tools.ps1) talks to this controller.
#>
$ErrorActionPreference = "Stop"

Write-Host "== Installing Argo Rollouts controller ==" -ForegroundColor Cyan
kubectl create namespace argo-rollouts --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argo-rollouts -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml

Write-Host "`n== Waiting for the controller to be ready ==" -ForegroundColor Cyan
kubectl -n argo-rollouts rollout status deploy/argo-rollouts --timeout=120s

Write-Host "`nArgo Rollouts controller is up." -ForegroundColor Green
Write-Host "Verify the plugin works:  kubectl argo rollouts version" -ForegroundColor Green
