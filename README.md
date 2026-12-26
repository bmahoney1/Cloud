# Multi-cloud platform engineering lab

This repository is a **shared, containerized API** deployed to **Azure (AKS)**, **AWS (EKS)**, and **GCP (GKE)** with **Terraform** for cloud foundations and **GitHub Actions** for CI/CD. Deploy and destroy are **manual**, gated workflows so sprint clusters do not spin up on every push and teardown is deliberate.

## Layout

| Path | Purpose |
|------|---------|
| `app/` | FastAPI service (`/healthz`, `/version`) and multi-stage non-root `Dockerfile` |
| `k8s/helm/lab-api` | Workload chart: `Namespace`, `Deployment`, `Service`, probes, requests/limits |
| `infra/azure/` | Resource group, ACR, AKS, Key Vault, `AcrPull`, GitHub OIDC UAMI (optional) |
| `infra/aws/` | VPC, ECR, EKS, IRSA + Pod Identity agent, GitHub OIDC IAM role (optional) |
| `infra/gcp/` | Artifact Registry, GKE, Workload Identity for app + GitHub WIF (optional) |
| `scripts/` | `kind`/`k3d` smoke tests, safe `terraform destroy` wrapper, tolerant Helm uninstall |
| `.github/workflows/` | `ci.yml` plus per-cloud `deploy-*.yml` / `destroy-*.yml` (`workflow_dispatch` only) |

## Architecture decisions

### 1. Terraform vs Kubernetes ownership

- **Terraform** creates durable **platform** resources: networking, registries, managed Kubernetes control planes, IAM/OIDC wiring, and cloud-specific pull permissions (for example Azure **`AcrPull`** on the kubelet identity).
- **Helm** (under `k8s/`) owns **application** resources: namespace `lab-workloads`, Deployment, Service, probes, and resource quotas. Those change every sprint without reprovisioning the cluster.
- **Namespaces are not created in Terraform** so CI can roll forward/back workload definitions independently. The Helm chart includes the `Namespace` object so the first deploy is self-contained once the cluster API is reachable.

### 2. Separate deploy and destroy workflows

- All `deploy-*.yml` and `destroy-*.yml` files use **`workflow_dispatch`** only (no push-triggered cluster lifecycle).
- Each job targets a GitHub **Environment** (`azure-<env>`, `aws-<env>`, `gcp-<env>`). Configure **required reviewers** and **deployment branches** on those environments so production-adjacent subscriptions/projects need human approval.
- Destroy workflows require typing **`DESTROY`** in `confirm_destroy`, in addition to environment gates—two layers against accidental deletion.

### 3. State isolation

- **One remote backend per cloud** (placeholders in `infra/*/versions.tf`):
  - Azure: storage container key `lab/azure/<env>.tfstate`
  - AWS: S3 key `lab/aws/<env>.tfstate` + DynamoDB lock table
  - GCP: GCS prefix `lab/gcp/<env>`
- **Never commit** `.tfstate` or `.terraform/` (see `.gitignore`). Bootstrap state storage once per organization; it is **outside** sprint Terraform and **remains after destroy** (small ongoing storage cost).
- Use **distinct `env` values** per sprint (`sprint-2025-12-a`) so state keys do not collide.

### 4. Cost and teardown discipline (3-day sprints)

1. Run **`Destroy <cloud>`** when the sprint ends; do not rely on auto-expiry.
2. Destroy runs **Helm/workload cleanup first** (best effort if the cluster is already gone), then **`terraform destroy -auto-approve`**.
3. Review workflow **orphan scans** and the cloud console for:
   - **Azure**: leftover resource groups, public IPs, managed disks
   - **AWS**: NAT gateways, ELBv2, EBS volumes, EKS clusters still listed
   - **GCP**: forwarding rules, static IPs, orphaned disks
4. Check **billing / cost management** 24h after destroy; NAT and load balancers are the usual leaks.

## Authentication (no static keys)

| Cloud | CI push / deploy | Pod → cloud APIs |
|-------|------------------|------------------|
| Azure | `azure/login` + federated UAMI (`AZURE_CLIENT_ID`, tenant, subscription vars) | Kubelet/UAMI **`AcrPull`** (not ACR admin user) |
| AWS | `configure-aws-credentials` with OIDC **`role-to-assume`** | **IRSA** OIDC trust + optional **EKS Pod Identity** agent |
| GCP | `google-github-actions/auth` **Workload Identity Federation** | K8s SA `lab-workloads/lab-api` → GSA **`roles/iam.workloadIdentityUser`** |

Wire `github_oidc_*` variables in Terraform examples when bootstrapping federated credentials; GitHub Environment **variables** hold account/subscription/project IDs and provider/resource names.

## Local development

```bash
cd app && pip install -r requirements.txt && pytest -q
docker build -t lab-api:dev app
chmod +x scripts/*.sh
./scripts/kind-smoke.sh   # or ./scripts/k3d-smoke.sh
```

Safe destroy locally:

```bash
./scripts/terraform-destroy.sh azure dev
# or pass DESTROY as third arg for automation matching CI
./scripts/terraform-destroy.sh aws sprint-001 DESTROY
```

## GitHub setup checklist

1. Create environments: `azure-dev`, `aws-dev`, `gcp-dev` (or per-sprint names matching workflow `environment:` labels).
2. Add protection rules (reviewers) on **destroy** environments at minimum; prefer both deploy and destroy.
3. Configure cloud-specific **Variables** on each environment (see workflow files for `vars.*` names).
4. Replace `REPLACE_*` backend settings in Terraform and run a one-time `terraform init` / bootstrap for remote state.
5. Copy `infra/*/terraform.tfvars.example` to local `terraform.tfvars` (gitignored if you add `*.tfvars` to ignore—currently only examples are committed).

## CI

`ci.yml` on PR/push to `main`: Python tests, Docker build, `terraform fmt -check` + `validate` per cloud, Helm lint/template, Trivy fs/config scans (non-blocking severity reporting with `exit-code: 0` for lab friendliness—tighten for production forks).

## API

- `GET /healthz` → `{"status":"ok"}`
- `GET /version` → `{"version":"...","build_sha":"..."}`

Environment variables `APP_VERSION` and `BUILD_SHA` are set from Helm at deploy time.