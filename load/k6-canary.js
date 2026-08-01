// k6 load script — generates steady traffic against the service during a canary.
//
// WHY THIS MATTERS: the canary analysis judges the NEW version on its real
// error rate and latency. With no traffic, a broken canary produces zero
// errors (0 requests => 0 failures) and would look "healthy". This script keeps
// a constant request rate flowing so the analysis has real signal to act on.
//
// It also demonstrates k6 "thresholds": client-side SLOs that make the k6 run
// itself PASS/FAIL — the same reliability thinking, enforced from the outside.
//
// Run against the port-forwarded service (see scripts/load.ps1):
//   k6 run -e BASE_URL=http://localhost:8080 load/k6-canary.js

import http from "k6/http";
import { check, sleep } from "k6";

const BASE_URL = __ENV.BASE_URL || "http://localhost:8080";

export const options = {
  // Hold ~50 virtual users for 5 minutes — long enough to cover a full canary.
  scenarios: {
    steady: {
      executor: "constant-vus",
      vus: 50,
      duration: __ENV.DURATION || "5m",
    },
  },
  // Client-side SLOs. If the aggregate breaches these, `k6 run` exits non-zero
  // (useful as a CI gate). These mirror the server-side canary SLO.
  thresholds: {
    http_req_failed: ["rate<0.05"], // <5% of requests may fail
    http_req_duration: ["p(95)<500"], // p95 under 500ms
  },
};

export default function () {
  // /work is the endpoint that carries the injected errors/latency, so it is
  // the meaningful thing to load.
  const res = http.get(`${BASE_URL}/work`);
  check(res, {
    "status is 200": (r) => r.status === 200,
  });
  // ~10 requests/sec per VU.
  sleep(0.1);
}
