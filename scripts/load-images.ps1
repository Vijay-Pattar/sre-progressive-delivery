<#
.SYNOPSIS
    Pre-load all third-party images into kind (for restricted / TLS-inspected
    networks where the cluster nodes can't pull from public registries).

.DESCRIPTION
    On a corporate network with TLS inspection, your host Docker trusts the
    company CA but the kind NODES do not — so in-cluster image pulls fail with
    "x509: certificate signed by unknown authority". The fix is to pull on the
    HOST (which trusts the CA) and load into kind.

    Extra wrinkle with Docker Desktop's containerd image store: a straight
    `kind load docker-image` of a multi-arch image can fail with
    "content digest ... not found". Re-wrapping the image with a one-line
    passthrough build flattens it to a single-arch local image that loads cleanly.

    Run this AFTER `up.ps1` and BEFORE deploy-platform / install-rollouts if you
    are on such a network. On an open network you don't need it — pods pull normally.
#>
$ErrorActionPreference = "Stop"
$Cluster = "sre-demo"
$tmp = Join-Path $env:TEMP "kind-image-wrap"
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

$images = @(
    "prom/prometheus:v2.53.0",
    "grafana/grafana:11.1.0",
    "quay.io/argoproj/argo-rollouts:v1.9.1",
    "jaegertracing/all-in-one:1.57",
    "otel/opentelemetry-collector-contrib:0.104.0",
    "busybox:1.36"
)

foreach ($img in $images) {
    Write-Host "== $img ==" -ForegroundColor Cyan
    docker pull $img | Out-Null
    # Re-wrap to single-arch so Docker Desktop's containerd store exports it cleanly.
    $safe = ($img -replace '[:/]', '_')
    $df = Join-Path $tmp "Dockerfile.$safe"
    "FROM $img" | Out-File -FilePath $df -Encoding ascii
    docker build --platform linux/amd64 -t $img -f $df $tmp | Out-Null
    kind load docker-image $img --name $Cluster
}

Write-Host "`nAll images loaded into kind. You can now deploy the platform." -ForegroundColor Green
