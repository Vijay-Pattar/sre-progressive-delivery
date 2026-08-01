# GitOps with Argo CD

This directory holds the Argo CD `Application` that manages the demo app the
GitOps way: **Git is the source of truth; Argo CD makes the cluster match Git.**

## Install Argo CD (into the same kind cluster)

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl -n argocd rollout status deploy/argocd-server --timeout=180s
```

## Point it at YOUR repo

Edit `application.yaml` and set `spec.source.repoURL` to your **public** fork,
then apply:

```bash
kubectl apply -f gitops/application.yaml
```

## Access the UI

```bash
kubectl -n argocd port-forward svc/argocd-server 8081:443
# open https://localhost:8081
# username: admin
# password:
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
```

## The demo story (great for interviews)

1. Change something in `deploy/rollout.yaml` (e.g. bump `replicas`), commit, push.
2. Argo CD detects the drift and **auto-syncs** — no `kubectl` from you.
3. Manually `kubectl scale` the rollout to a different number.
4. Argo CD **self-heals** it back to what Git says within seconds.

> Interview point: notice Argo CD (GitOps deploy) and Argo Rollouts
> (progressive delivery) are complementary. Argo CD decides *what* version Git
> wants; Argo Rollouts decides *how safely* to get there (canary + analysis).
