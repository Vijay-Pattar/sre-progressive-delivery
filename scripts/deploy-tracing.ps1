<#
.SYNOPSIS
    Deploy the tracing backend (OpenTelemetry Collector + Jaeger).

.DESCRIPTION
    Applies Jaeger (all-in-one) and the OTel Collector into the monitoring
    namespace. After this, restart/redeploy the app so it picks up the
    OTEL_EXPORTER_OTLP_ENDPOINT env var and starts emitting spans.

    View traces:  kubectl -n monitoring port-forward svc/jaeger 16686:16686
                  then open http://localhost:16686 and pick service "sre-demo-app".
#>
$ErrorActionPreference = "Stop"
$root = Join-Path $PSScriptRoot ".."

Write-Host "== Deploying Jaeger + OpenTelemetry Collector ==" -ForegroundColor Cyan
kubectl apply -f (Join-Path $root "observability/jaeger.yaml")
kubectl apply -f (Join-Path $root "observability/otel-collector.yaml")

kubectl -n monitoring rollout status deploy/jaeger --timeout=120s
kubectl -n monitoring rollout status deploy/otel-collector --timeout=120s

Write-Host "`nTracing backend is up." -ForegroundColor Green
Write-Host "View traces: kubectl -n monitoring port-forward svc/jaeger 16686:16686 -> http://localhost:16686" -ForegroundColor Green
