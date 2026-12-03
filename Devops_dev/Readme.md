# 🔧 Observability Project [ AWS DevOps ]

A production-style CI/CD pipeline for a containerized Python (FastAPI) app on Amazon EKS, with
infrastructure as code (Terraform), per-environment deployments and Prometheus + Grafana monitoring.

```
git push (dev | staging | master)
   │
   ▼
GitHub Actions ──OIDC──► AWS IAM role (no stored keys)
   │  build image, tag with commit SHA
   ▼
Amazon ECR
   │  kubectl apply  →  namespace dev | staging | prod
   ▼
Amazon EKS ── ALB (Ingress) ──► observability-app pods ──► /metrics
                                                         │
                                       Prometheus ◄──────┘ (pod discovery)
                                           │
                                        Grafana
```

## What it demonstrates

| Area | How |
|---|---|
| Containerization | Slim, non-root Python 3.12 image (`docker/Dockerfile`) |
| Infrastructure as code | Terraform: VPC, subnets, EKS cluster + node group, IAM, add-ons |
| CI | GitHub Actions builds and pushes an image tagged with the commit SHA |
| CD | Branch → namespace deploys (`dev`, `staging`, `prod`) with `kubectl apply` |
| Safe rollouts | Readiness/liveness probes, `maxUnavailable: 0`, rollout check, automatic rollback |
| Autoscaling | HorizontalPodAutoscaler (2–10 pods at 60% CPU) backed by metrics-server |
| Ingress | AWS Load Balancer Controller creates an internet-facing ALB |
| Security | GitHub OIDC (no access keys), non-root containers, internal-only monitoring, Grafana password in a Secret |
| Observability | App exposes request count and latency; Prometheus discovers pods by annotation; Grafana pre-wired |

## 📁 Project structure

```
Observe/
├── .github/workflows/deployment.yml    # CI/CD pipeline
└── Devops_dev/
    ├── app/
    │   ├── main.py                     # FastAPI app + Prometheus metrics
    │   └── requirements.txt
    ├── docker/
    │   └── Dockerfile
    ├── kubernetes/                     # applied into each environment namespace
    │   ├── deployment.yaml
    │   ├── service.yaml
    │   ├── ingress.yaml
    │   ├── hpa.yaml
    │   └── cluster/namespaces.yaml     # dev, staging, prod
    ├── monitoring/                     # shared, in the "monitoring" namespace
    │   ├── 00-namespace.yaml
    │   ├── prometheus.yaml
    │   └── grafana.yaml
    ├── terraform/
    │   ├── versions.tf  provider.tf  variables.tf  outputs.tf
    │   ├── vpc.tf  eks.tf
    │   ├── addons.tf                   # LB controller, metrics-server, Pod Identity
    │   ├── github-oidc.tf              # IAM role for GitHub Actions
    │   └── policies/aws-load-balancer-controller.json
    └── scripts/deploy.sh               # manual deploy, same steps as CI
```

## App endpoints

| Path | Purpose |
|---|---|
| `/` | Sample endpoint |
| `/health` | Used by readiness/liveness probes and the ALB health check |
| `/metrics` | Prometheus metrics: `app_requests_total{method,path,status}`, `app_request_duration_seconds` |

## 🚀 Setup

**Prerequisites:** AWS CLI (logged in), Terraform ≥ 1.5, kubectl, Docker, and an existing ECR
repository named `observability-app` in `ap-south-1`.

### 1. Infrastructure

```bash
cd Devops_dev/terraform
terraform init -upgrade
terraform plan      # review: the EKS cluster must NOT be replaced
terraform apply
```

If the account already has a GitHub OIDC provider, add `-var create_github_oidc_provider=false`.

Then point kubectl at the cluster (command is also in the `configure_kubectl` output):

```bash
aws eks update-kubeconfig --region ap-south-1 --name devops-eks-cluster
```

### 2. GitHub

- Add repo secret **`AWS_ROLE_ARN`** = `terraform output -raw github_actions_role_arn`
- Delete the old `AWS_ACCESS_KEY` / `AWS_SECRET_KEY` secrets (and deactivate that IAM user's keys)
- Optional: Settings → Environments → `prod` → add a required reviewer to approve production deploys

### 3. Monitoring

```bash
kubectl apply -f Devops_dev/monitoring/00-namespace.yaml
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user=admin \
  --from-literal=admin-password='<choose-a-strong-password>'
kubectl apply -f Devops_dev/monitoring/
```

### 4. Deploy

Push to `dev`, `staging` or `master`, or deploy manually:

```bash
Devops_dev/scripts/deploy.sh dev      # needs envsubst (gettext) installed
```

Get the app URL (the ALB takes a couple of minutes to provision):

```bash
kubectl get ingress observability-ingress -n prod
```

## 📊 Monitoring access

Prometheus and Grafana are internal only. Use port-forwarding:

```bash
kubectl -n monitoring port-forward svc/grafana-service 3000:3000        # http://localhost:3000
kubectl -n monitoring port-forward svc/prometheus-service 9090:9090     # http://localhost:9090
```

Useful queries:

```promql
sum by (namespace) (rate(app_requests_total[5m]))                                  # requests/sec per env
histogram_quantile(0.95, sum by (le, namespace) (rate(app_request_duration_seconds_bucket[5m])))  # p95 latency
sum by (namespace) (rate(app_requests_total{status=~"5.."}[5m]))                   # error rate
```

## Migrating from the earlier version

Production used to run in the `default` namespace with public LoadBalancers. After the first
successful deploy to `prod`, remove the old resources:

```bash
kubectl delete deployment observability-app -n default
kubectl delete service observability-service -n default
kubectl delete ingress observability-ingress -n default --ignore-not-found
kubectl delete hpa observability-hpa -n default --ignore-not-found
kubectl delete deployment prometheus grafana -n default --ignore-not-found
kubectl delete service prometheus-service grafana-service -n default --ignore-not-found
```

## Known limitations / next steps

- Nodes run in public subnets. Production setups use private subnets + NAT gateway (requires recreating the cluster).
- Terraform state is local. Move it to an S3 backend with locking.
- The EKS version is not pinned in Terraform.
- Prometheus/Grafana use `emptyDir`, so data is lost on restart. Add PersistentVolumeClaims or use `kube-prometheus-stack`.
- Each environment's Ingress creates its own ALB; ALB `group.name` + host rules can share one.
- CI could add unit tests, linting and image scanning (e.g. Trivy).
