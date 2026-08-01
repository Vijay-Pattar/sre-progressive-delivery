<#
.SYNOPSIS
    Install the observability platform (Prometheus + Grafana) into the cluster.

.DESCRIPTION
    Applies, in order:
      1. namespaces (monitoring, demo)
      2. Prometheus RBAC + config + deployment
      3. Grafana provisioning + the SLO dashboard (as a ConfigMap built from
         platform/grafana/dashboard-slo.json) + deployment
    Then waits for both to become Ready.

    Idempotent: safe to re-run. Re-running picks up any dashboard/query edits.
#>
$ErrorActionPreference = "Stop"
$root = Join-Path $PSScriptRoot ".."

Write-Host "== Namespaces ==" -ForegroundColor Cyan
kubectl apply -f (Join-Path $root "platform/namespaces.yaml")

Write-Host "`n== Prometheus ==" -ForegroundColor Cyan
kubectl apply -f (Join-Path $root "platform/prometheus/rbac.yaml")
kubectl apply -f (Join-Path $root "platform/prometheus/config.yaml")
kubectl apply -f (Join-Path $root "platform/prometheus/deployment.yaml")

Write-Host "`n== Grafana ==" -ForegroundColor Cyan
kubectl apply -f (Join-Path $root "platform/grafana/provisioning.yaml")
# Build the dashboard ConfigMap from the JSON file so the JSON stays a real,
# editable, version-controlled artifact (not embedded YAML).
$dash = Join-Path $root "platform/grafana/dashboard-slo.json"
kubectl create configmap grafana-dashboards `
    --namespace monitoring `
    --from-file=slo.json=$dash `
    --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f (Join-Path $root "platform/grafana/deployment.yaml")

Write-Host "`n== Waiting for rollouts ==" -ForegroundColor Cyan
kubectl -n monitoring rollout status deploy/prometheus --timeout=120s
kubectl -n monitoring rollout status deploy/grafana --timeout=120s

Write-Host "`nObservability platform is up." -ForegroundColor Green
Write-Host "  Prometheus -> http://localhost:9090" -ForegroundColor Green
Write-Host "  Grafana    -> http://localhost:3000  (dashboard: SRE / Service SLO)" -ForegroundColor Green
