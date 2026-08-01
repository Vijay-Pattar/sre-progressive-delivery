# Service SLIs, SLOs, and Error Budget

This file is the single source of truth for *what "healthy" means* for the demo
service. The Grafana dashboard and the Argo Rollouts analysis both implement the
numbers defined here.

## Definitions (know these cold for interviews)

| Term | Meaning | Example here |
|------|---------|--------------|
| **SLI** | *Service Level Indicator* — a measured number. | Availability = successful requests ÷ total requests |
| **SLO** | *Service Level Objective* — the target for an SLI. | 99% of requests succeed over 30 days |
| **SLA** | *Service Level Agreement* — a contract with consequences (refunds/penalties) if the SLO is missed. | (none — this is a demo; SLAs are a business/legal artifact) |
| **Error budget** | 100% − SLO. The amount of failure you are *allowed*. | 1% of requests may fail |
| **Burn rate** | How fast you are consuming the error budget, relative to "spend it evenly." | 1.0 = on pace; 14.4 = burning 14× too fast |

Key insight: an SLO is not "never fail." It's "fail no more than the budget."
The error budget turns reliability into a number you can *spend* — on faster
releases, risky experiments, etc. If the budget is healthy, ship faster; if it's
exhausted, freeze features and fix reliability.

## Our SLOs

| SLI | Definition (PromQL idea) | SLO target |
|-----|--------------------------|------------|
| **Availability** | non-5xx ÷ total requests | **99%** |
| **Latency (p95)** | 95th percentile of request duration | **< 500 ms** |

## The RED method (how we measure a request-driven service)

- **R**ate — `sum(rate(app_http_requests_total[1m]))` → requests per second
- **E**rrors — same counter filtered by `http_status=~"5.."` → failing req/s
- **D**uration — `histogram_quantile(0.95, ...)` → p95 latency

(RED is for request-driven services. Its sibling **USE** — Utilization,
Saturation, Errors — is for resources like CPU/disk. Good to mention both.)

## Error-budget math (worked example)

- SLO = 99% availability → error budget = **1%** of requests.
- Suppose 30-day traffic = 100,000,000 requests.
- Budget = 1% = **1,000,000** allowed failures over 30 days.

### Burn rate
`burn_rate = observed_error_ratio / (1 − SLO)`

- If 1% of requests are currently failing and the SLO allows 1%: burn = 1.0 → on pace.
- If 14.4% are failing: burn = 14.4 → at this rate you'd exhaust a 30-day
  budget in **~2 days**. That's why 14.4 is the classic "fast-burn" page
  threshold (it's the multiplier that burns a 30-day budget in ~2 days over a
  1-hour window, per Google's multi-window burn-rate alerting).

### Multi-window burn-rate alerting (why two windows)
Real alerting uses *two* windows, e.g. a fast one (1h) and a slow one (6h), and
alerts only when both agree. The short window makes the alert *fire fast*; the
long window keeps it from *flapping* on a brief spike. We keep a single-window
burn-rate stat on the dashboard for clarity, and note the two-window design here.

## How this connects to the rollout

The canary analysis (`deploy/analysis-template.yaml`) reuses the **same**
availability SLI: if the canary's success rate drops below 95% (a deliberately
tighter, faster gate than the 99% long-term SLO, so a bad build is caught in
seconds rather than after burning real budget), the rollout aborts and reverts.
