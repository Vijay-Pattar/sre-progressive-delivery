# Optional: run the platform on real AWS EKS

> **This is entirely optional.** The whole project runs free on `kind`. This
> module exists only to produce a "ran it on real managed Kubernetes" artifact.
> It is designed to be **applied, screenshotted, and destroyed the same day.**

## 💸 Cost — read first

| Resource | Notes |
|----------|-------|
| EKS control plane | ~$0.10/hr (**not** free tier) |
| 1× t3.small node | small hourly cost |
| NAT gateway | small hourly + data cost |

A 1–2 hour demo costs **well under $1**. Leaving it running a month is **$70+**.
**`terraform destroy` as soon as you have your screenshots.**

## Prerequisites

- An AWS account + `aws` CLI configured (`aws configure`) with permissions for
  EKS/EC2/VPC/IAM.
- `terraform` and `kubectl` installed.
- No secrets go in this repo. Credentials live in your local AWS config only.

## Runbook (apply → prove → destroy)

```bash
cd terraform/eks

# 1. Create the cluster (~15 min).
terraform init
terraform apply            # review the plan, type yes

# 2. Point kubectl at EKS (copy the command from the output).
aws eks update-kubeconfig --region ap-south-1 --name sre-demo
kubectl get nodes          # should show your EKS node(s)

# 3. Deploy the SAME platform + app you ran on kind.
kubectl apply -f ../../platform/namespaces.yaml
kubectl apply -f ../../platform/prometheus/
kubectl apply -f ../../platform/grafana/provisioning.yaml
kubectl create configmap grafana-dashboards -n monitoring \
  --from-file=slo.json=../../platform/grafana/dashboard-slo.json \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f ../../platform/grafana/deployment.yaml
kubectl apply -n argo-rollouts -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml
# (image: push to a registry or use `kubectl` with a public image; see note)
kubectl apply -f ../../deploy/

# 4. Screenshot: `kubectl get nodes`, the rollout, the Grafana dashboard.

# 5. 🔥 DESTROY EVERYTHING.
terraform destroy          # type yes
```

> Image note: kind used `kind load`. On EKS you need the image in a registry the
> cluster can pull from (e.g. push to GHCR/ECR and set the Rollout image), since
> there is no `kind load` equivalent. For a pure "it runs on EKS" screenshot you
> can also point the Rollout at any public image; the rollout mechanics are the
> same.

## Verify you're not being billed

After `terraform destroy`, confirm in the AWS console that the EKS cluster,
EC2 instances, and NAT gateway are gone. Also glance at the Billing dashboard
the next day.
