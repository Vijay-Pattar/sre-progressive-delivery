# SRE Progressive Delivery Platform

[![CI](https://github.com/YOUR_USERNAME/sre-progressive-delivery/actions/workflows/ci.yml/badge.svg)](https://github.com/YOUR_USERNAME/sre-progressive-delivery/actions/workflows/ci.yml)
[![e2e auto-rollback](https://github.com/YOUR_USERNAME/sre-progressive-delivery/actions/workflows/e2e-auto-rollback.yml/badge.svg)](https://github.com/YOUR_USERNAME/sre-progressive-delivery/actions/workflows/e2e-auto-rollback.yml)

> 🟢 **This is live proof, not a claim.** The *e2e auto-rollback* badge above runs
> a real Kubernetes cluster on every push, ships a deliberately broken release,
> and **asserts the platform rolls it back automatically**. Click it to watch a
> recent run.

A self-contained platform that performs **automated canary deployments with
metric-driven auto-rollback**. When a bad version ships, the platform detects the
error-rate breach from **Prometheus** and **automatically rolls it back** — no
human intervention. Runs entirely free on a local **kind** Kubernetes cluster.

> This is a reliability-engineering project. The app is deliberately tiny; the
> point is the **progressive-delivery + SRE machinery** around it: Argo Rollouts,
> Prometheus-based analysis, SLOs/error budgets, k6 load, and OpenTelemetry.

---

## Demo — a broken release rolling itself back

![Auto-rollback in action](docs/auto-rollback.gif)

*A v2 that fails 40% of requests is deployed. Argo Rollouts holds it at 20% while
the Prometheus analysis measures its success rate (~62%, below the 95% gate),
then aborts and reverts to the healthy v1 — no human involved.*

## The one thing to understand

A new release does **not** replace the old one all at once. Instead:

1. **Argo Rollouts** sends a small slice of pods to the new version (a *canary*).
2. It runs an **AnalysisRun** that queries **Prometheus** for the canary's real
   **success rate** and **p95 latency**.
3. If the canary is healthy, traffic steps up: 20% → 40% → 60% → 80% → 100%.
4. If the canary breaches the SLO, the rollout **aborts and reverts to stable —
   automatically.**

We *prove* step 4 by deploying a version that fails 40% of requests on purpose
and watching the platform roll it back on its own.

```
                        kind cluster (local, free)
  ┌──────────────────────────────────────────────────────────────────┐
  │  k6 load ─▶ Service ─▶ Rollout ──┬── stable ReplicaSet (v1)        │
  │                                  └── canary  ReplicaSet (v2)       │
  │                                          │                         │
  │   Argo Rollouts controller ──runs──▶ AnalysisRun                   │
  │            │                             │ queries                 │
  │            │                             ▼                         │
  │            │                        Prometheus ◀─ /metrics (RED)   │
  │            ▼                             │                         │
  │   abort + rollback on breach        Grafana (SLO dashboards)       │
  │                                                                    │
  │   App ─OTLP▶ OTel Collector ─▶ Jaeger (distributed traces)         │
  └──────────────────────────────────────────────────────────────────┘
   GitOps: Argo CD syncs this repo ▶ cluster    IaC: Terraform ▶ EKS (optional)
```

---

## Tech stack

| Area | Tool | Role |
|------|------|------|
| Progressive delivery | **Argo Rollouts** | Canary strategy + automated analysis/rollback |
| Metrics | **Prometheus** | Scrapes RED metrics; the analysis data source |
| Dashboards | **Grafana** | SLO / RED / error-budget-burn dashboard |
| Load | **k6** | Drives traffic so the canary analysis has real signal |
| Tracing | **OpenTelemetry + Jaeger** | Distributed traces (the 3rd pillar) |
| GitOps | **Argo CD** | Declarative, self-healing deploys from Git |
| IaC | **Terraform** | Optional AWS EKS module (apply→screenshot→destroy) |
| Cluster | **kind** | Free local Kubernetes |
| App | Python / Flask / Gunicorn | Small service with tunable error rate + latency |

---

## Quick start

> Prereqs installed by `scripts/install-tools.ps1`: kind, helm, k6, and the
> Argo Rollouts kubectl plugin. You already need docker + kubectl.

```powershell
# 0. Install tools (once)
powershell -ExecutionPolicy Bypass -File scripts/install-tools.ps1

# 1. Create the cluster
powershell -ExecutionPolicy Bypass -File scripts/up.ps1

# 2. Install the platform (Prometheus + Grafana) and Argo Rollouts
powershell -ExecutionPolicy Bypass -File scripts/deploy-platform.ps1
powershell -ExecutionPolicy Bypass -File scripts/install-rollouts.ps1

# 3. Deploy the app (v1) and optionally tracing
powershell -ExecutionPolicy Bypass -File scripts/deploy-app.ps1
powershell -ExecutionPolicy Bypass -File scripts/deploy-tracing.ps1

# 4. In a SECOND terminal, start load so the analysis has traffic
powershell -ExecutionPolicy Bypass -File scripts/load.ps1
```

On Linux/macOS or with GNU Make installed, the same steps are `make up`,
`make platform`, `make rollouts`, `make deploy`, `make tracing`, `make load`.

### See the two demos

```powershell
# Happy path: a healthy v2 is progressively promoted to 100%
powershell -ExecutionPolicy Bypass -File scripts/canary-good.ps1

# THE money shot: a broken v2 is auto-rolled-back
powershell -ExecutionPolicy Bypass -File scripts/canary-bad.ps1
```

Watch live in another terminal:
```powershell
kubectl argo rollouts -n demo get rollout sre-demo-app --watch
```

### Consoles

| UI | URL | Notes |
|----|-----|-------|
| Grafana | http://localhost:3001 | Dashboard: **SRE / Service SLO** |
| Prometheus | http://localhost:9090 | Try `rate(app_http_requests_total[1m])` |
| Jaeger | `kubectl -n monitoring port-forward svc/jaeger 16686:16686` | service = `sre-demo-app` |

---

## Troubleshooting

**`ImagePullBackOff` with `x509: certificate signed by unknown authority`** —
you're on a network with TLS inspection (common on corporate laptops). Your host
Docker trusts the company CA but the kind nodes don't, so in-cluster pulls fail.
Fix: pull on the host and load into kind:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/load-images.ps1
```

Then restart any stuck deployments (`kubectl rollout restart deploy/<name> -n <ns>`).
On an open network you don't need this — pods pull normally.

**`Bind for 0.0.0.0:3000 failed: port is already allocated`** — something else on
your host uses that port. This project maps Grafana to **3001** for that reason;
if 8080/9090/3001 clash too, edit the `hostPort`s in `cluster/kind-config.yaml`.

**Patching the rollout blanks the image** — use a JSON patch that replaces only
the `env` array (see `deploy/patch-v2-*.json`), not a merge patch. The demo
scripts already do this.

## Repository layout

```
app/                     Flask service (RED metrics + tunable error/latency knobs)
Dockerfile               Rootless, multi-stage image
cluster/kind-config.yaml kind cluster (1 control-plane + 2 workers, port maps)
platform/                Prometheus (RBAC, config, deploy) + Grafana (dashboards)
deploy/                  Rollout + AnalysisTemplate + Services  ⭐ the core
load/k6-canary.js        k6 load scenario with client-side SLO thresholds
observability/           OpenTelemetry Collector + Jaeger
gitops/                  Argo CD Application (declarative deploy)
terraform/eks/           Optional real-cloud module (cost-guarded)
slo/slo.md               SLI/SLO definitions + error-budget math
scripts/                 One-command lifecycle (PowerShell)
slo/slo.md               SLI/SLO definitions + error-budget math
```

---

## Learn more

- **[slo/slo.md](slo/slo.md)** — SLI/SLO definitions and error-budget math.
- **[DEMO.md](DEMO.md)** — how to run and record the auto-rollback demo.
- **[gitops/README.md](gitops/README.md)** — the GitOps (Argo CD) walkthrough.
- **[terraform/eks/README.md](terraform/eks/README.md)** — optional real-cloud (EKS) runbook.

---

## Before you publish this repo (checklist)

- [ ] Replace `YOUR_USERNAME` in this README, the CI badge, and
      `gitops/application.yaml` with your GitHub username.
- [ ] Do **not** commit any personal files (resume, etc.) into this repo.
- [ ] No secrets are needed anywhere — keep it that way.
- [ ] If you ran the EKS module, confirm `terraform destroy` completed.
