<#
.SYNOPSIS
    Create the kind cluster (Windows-native equivalent of `make up`).
#>
$ErrorActionPreference = "Stop"
$Cluster = "sre-demo"
$Config  = Join-Path $PSScriptRoot "..\cluster\kind-config.yaml"

Write-Host "== Creating kind cluster '$Cluster' ==" -ForegroundColor Cyan
kind create cluster --name $Cluster --config $Config --wait 120s

Write-Host "`n== Cluster info ==" -ForegroundColor Cyan
kubectl cluster-info --context "kind-$Cluster"
kubectl get nodes
Write-Host "`nCluster is up. Context: kind-$Cluster" -ForegroundColor Green
