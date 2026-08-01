.PHONY: help preflight up down deploy load canary-good break status watch dashboards clean test lint

CLUSTER ?= sre-demo
IMAGE   ?= sre-demo-app
KIND_CONFIG ?= cluster/kind-config.yaml

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

preflight: ## Verify required tools are installed
	@for t in docker kubectl kind helm k6; do \
		command -v $$t >/dev/null 2>&1 && echo "  [ok]  $$t" || echo "  [!!]  $$t MISSING"; \
	done

up: ## Create the kind cluster
	kind create cluster --name $(CLUSTER) --config $(KIND_CONFIG) --wait 120s
	kubectl cluster-info --context kind-$(CLUSTER)
	kubectl get nodes

down: ## Delete the kind cluster
	kind delete cluster --name $(CLUSTER)

platform: ## Install Prometheus + Grafana into the cluster
	kubectl apply -f platform/namespaces.yaml
	kubectl apply -f platform/prometheus/rbac.yaml
	kubectl apply -f platform/prometheus/config.yaml
	kubectl apply -f platform/prometheus/deployment.yaml
	kubectl apply -f platform/grafana/provisioning.yaml
	kubectl create configmap grafana-dashboards --namespace monitoring \
		--from-file=slo.json=platform/grafana/dashboard-slo.json \
		--dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -f platform/grafana/deployment.yaml
	kubectl -n monitoring rollout status deploy/prometheus --timeout=120s
	kubectl -n monitoring rollout status deploy/grafana --timeout=120s
	@echo "Prometheus -> http://localhost:9090   Grafana -> http://localhost:3000"

rollouts: ## Install the Argo Rollouts controller
	kubectl create namespace argo-rollouts --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -n argo-rollouts -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml
	kubectl -n argo-rollouts rollout status deploy/argo-rollouts --timeout=120s

deploy: ## Build+load image and deploy the v1 Rollout
	docker build -t $(IMAGE):v1 --build-arg APP_VERSION=1.0.0 .
	kind load docker-image $(IMAGE):v1 --name $(CLUSTER)
	kubectl apply -f deploy/analysis-template.yaml
	kubectl apply -f deploy/services.yaml
	kubectl apply -f deploy/rollout.yaml
	kubectl argo rollouts -n demo status sre-demo-app --timeout 120s

watch: ## Watch the rollout live
	kubectl argo rollouts -n demo get rollout sre-demo-app --watch

canary-good: ## Deploy a healthy v2 (expect promotion)
	kubectl -n demo patch rollout sre-demo-app --type merge -p '{"spec":{"template":{"spec":{"containers":[{"name":"app","env":[{"name":"APP_VERSION","value":"2.0.0"},{"name":"ERROR_RATE","value":"0.0"},{"name":"EXTRA_LATENCY_MS","value":"0"}]}]}}}}'
	kubectl argo rollouts -n demo get rollout sre-demo-app --watch

break: ## Deploy a BROKEN v2 (expect auto-rollback)
	kubectl -n demo patch rollout sre-demo-app --type merge -p '{"spec":{"template":{"spec":{"containers":[{"name":"app","env":[{"name":"APP_VERSION","value":"2.0.0"},{"name":"ERROR_RATE","value":"0.4"},{"name":"EXTRA_LATENCY_MS","value":"0"}]}]}}}}'
	kubectl argo rollouts -n demo get rollout sre-demo-app --watch

load: ## Port-forward + run k6 load (run in its own terminal)
	kubectl -n demo port-forward svc/sre-demo-app 8080:80 & \
	sleep 3 && k6 run -e BASE_URL=http://localhost:8080 load/k6-canary.js

tracing: ## Deploy Jaeger + OpenTelemetry Collector
	kubectl apply -f observability/jaeger.yaml
	kubectl apply -f observability/otel-collector.yaml
	kubectl -n monitoring rollout status deploy/jaeger --timeout=120s
	kubectl -n monitoring rollout status deploy/otel-collector --timeout=120s
	@echo "Jaeger UI: kubectl -n monitoring port-forward svc/jaeger 16686:16686 -> http://localhost:16686"

# ---- lower-level helpers ----

build: ## Build the app image
	docker build -t $(IMAGE):v1 --build-arg APP_VERSION=1.0.0 .
	docker build -t $(IMAGE):v2-good --build-arg APP_VERSION=2.0.0 .
	docker build -t $(IMAGE):v2-bad  --build-arg APP_VERSION=2.0.0 .

load-images: ## Load app images into kind
	kind load docker-image $(IMAGE):v1      --name $(CLUSTER)
	kind load docker-image $(IMAGE):v2-good --name $(CLUSTER)
	kind load docker-image $(IMAGE):v2-bad  --name $(CLUSTER)

test: ## Run app unit tests
	cd app && pytest -q

lint: ## Lint the app
	cd app && ruff check .

clean: ## Remove caches
	rm -rf app/.pytest_cache app/.ruff_cache app/.coverage **/__pycache__
