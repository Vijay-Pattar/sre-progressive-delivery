<#
.SYNOPSIS
    Build the app image, load it into kind, and deploy the initial (v1) Rollout.

.DESCRIPTION
    Steps:
      1. docker build the app image (single image; behaviour is env-driven).
      2. kind load it so the cluster can pull it without a registry.
      3. Apply the AnalysisTemplate, Services, and the Rollout.
      4. Wait for the Rollout to become Healthy at v1 (the baseline/stable).
#>
$ErrorActionPreference = "Stop"
$root = Join-Path $PSScriptRoot ".."
$Cluster = "sre-demo"
$Image = "sre-demo-app:v1"

Write-Host "== Build image ==" -ForegroundColor Cyan
docker build -t $Image --build-arg APP_VERSION=1.0.0 $root

Write-Host "`n== Load image into kind ==" -ForegroundColor Cyan
kind load docker-image $Image --name $Cluster

Write-Host "`n== Apply analysis template, services, rollout ==" -ForegroundColor Cyan
kubectl apply -f (Join-Path $root "deploy/analysis-template.yaml")
kubectl apply -f (Join-Path $root "deploy/services.yaml")
kubectl apply -f (Join-Path $root "deploy/rollout.yaml")

Write-Host "`n== Wait for the initial rollout to be healthy ==" -ForegroundColor Cyan
kubectl argo rollouts -n demo status sre-demo-app --timeout 120s

Write-Host "`nv1 is live and stable." -ForegroundColor Green
Write-Host "Watch it any time:  kubectl argo rollouts -n demo get rollout sre-demo-app --watch" -ForegroundColor Green
