# DEMO.md — how to run and record the auto-rollback demo

This is the sequence to capture the README's headline GIF: a broken release
being **automatically rolled back**.

## One-time setup

```powershell
powershell -ExecutionPolicy Bypass -File scripts/install-tools.ps1   # once
powershell -ExecutionPolicy Bypass -File scripts/up.ps1              # kind cluster
powershell -ExecutionPolicy Bypass -File scripts/deploy-platform.ps1 # prometheus+grafana
powershell -ExecutionPolicy Bypass -File scripts/install-rollouts.ps1
powershell -ExecutionPolicy Bypass -File scripts/deploy-app.ps1      # v1 stable
```

## The recording (3 terminals)

**Terminal 1 — load (start first, leave running):**
```powershell
powershell -ExecutionPolicy Bypass -File scripts/load.ps1
```

**Terminal 2 — the live rollout view (this is what you record):**
```powershell
kubectl argo rollouts -n demo get rollout sre-demo-app --watch
```

**Terminal 3 — first show the happy path, then the money shot:**
```powershell
# Healthy v2 -> promotes to 100%
powershell -ExecutionPolicy Bypass -File scripts/canary-good.ps1

# ...let it finish, then the broken one:
# Broken v2 -> AnalysisRun fails -> auto rollback to stable
powershell -ExecutionPolicy Bypass -File scripts/canary-bad.ps1
```

In Terminal 2 you'll see, for the bad release:
- a canary revision appear at weight 20
- the AnalysisRun go from `Running` to `Failed`
- the Rollout status go `Degraded`
- weight return to 0 and stable serve 100% — **no human action**

## What to capture for the repo

1. The `--watch` output showing `Failed` analysis + rollback (the GIF).
2. The Grafana **SRE / Service SLO** dashboard showing the error spike on the
   canary version and recovery (http://localhost:3000).
3. (Optional) A Jaeger trace (http://localhost:16686).

## Recording tools

- **Windows:** [ScreenToGif](https://www.screentogif.com/) (free) is the easiest
  for a terminal GIF. Or the built-in Xbox Game Bar (`Win+G`) for MP4.
- Save the GIF as `docs/auto-rollback.gif` and reference it in `README.md`.

## Reset between takes

```powershell
# Put it back to a clean v1 baseline
kubectl -n demo patch rollout sre-demo-app --type merge -p '{\"spec\":{\"template\":{\"spec\":{\"containers\":[{\"name\":\"app\",\"env\":[{\"name\":\"APP_VERSION\",\"value\":\"1.0.0\"},{\"name\":\"ERROR_RATE\",\"value\":\"0.0\"},{\"name\":\"EXTRA_LATENCY_MS\",\"value\":\"0\"}]}]}}}}'
```

## Full teardown

```powershell
kind delete cluster --name sre-demo
```
