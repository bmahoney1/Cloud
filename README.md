# Multi-cloud platform engineering lab

This repository is a **shared, containerized API** deployed to **Azure (AKS)**, **AWS (EKS)**, and **GCP (GKE)** with **Terraform** for cloud foundations and **GitHub Actions** for CI/CD. Deploy and destroy are **manual**, gated workflows so sprint clusters do not spin up on every push and teardown is deliberate.

## Layout

| Path | Purpose |
|------|---------|
| `app/` | FastAPI service (`/healthz`, `/version`) and multi-stage non-root `Dockerfile` |
| `bootstrap/` | One-time setup per cloud: state storage, GitHub login identity, GitHub environment variables |
| `k8s/helm/lab-api` | Workload chart: `Deployment`, `Service`, probes, requests/limits |
| `infra/azure/` | Resource group, ACR, AKS, `AcrPull` |
| `infra/aws/` | VPC, ECR, EKS, IRSA + Pod Identity agent |
| `infra/gcp/` | Artifact Registry, GKE, Workload Identity for app |
| `scripts/` | `kind`/`k3d` smoke tests, safe `terraform destroy` wrapper, tolerant Helm uninstall |
| `.github/workflows/` | `ci.yml` plus per-cloud `deploy-*.yml` / `destroy-*.yml` (`workflow_dispatch` only) |

## Architecture decisions

### 1. Terraform vs Kubernetes ownership

- **Terraform** creates durable **platform** resources: networking, registries, managed Kubernetes control planes, IAM/OIDC wiring, and cloud-specific pull permissions (for example Azure **`AcrPull`** on the kubelet identity).
- **Helm** (under `k8s/`) owns **application** resources: Deployment, Service, probes, and resource requests/limits, in namespace `lab-workloads`. Those change every sprint without reprovisioning the cluster.
- **Namespaces are not created in Terraform** so CI can roll forward/back workload definitions independently. The deploy workflows use `helm --create-namespace`, so the first deploy is self-contained once the cluster API is reachable.

### 2. Separate deploy and destroy workflows

- All `deploy-*.yml` and `destroy-*.yml` files use **`workflow_dispatch`** only (no push-triggered cluster lifecycle).
- Each job targets a GitHub **Environment** (`azure-<env>`, `aws-<env>`, `gcp-<env>`). Configure **required reviewers** and **deployment branches** on those environments so production-adjacent subscriptions/projects need human approval.
- Destroy workflows require typing **`DESTROY`** in `confirm_destroy`, in addition to environment gates—two layers against accidental deletion.

### 3. State isolation

- **One remote backend per cloud** (settings passed by the workflows with `-backend-config`):
  - Azure: storage container key `lab/azure/<env>.tfstate`
  - AWS: S3 key `lab/aws/<env>.tfstate` + DynamoDB lock table
  - GCP: GCS prefix `lab/gcp/<env>`
- **Never commit** `.tfstate` or `.terraform/` (see `.gitignore`). `bootstrap/` creates state storage once; it is **outside** sprint Terraform and **remains after destroy** (small ongoing storage cost).
- Use **distinct `env` values** per sprint (`sprint-2025-12-a`) so state keys do not collide.

### 4. Cost and teardown discipline (3-day sprints)

1. Run **`Destroy <cloud>`** when the sprint ends; do not rely on auto-expiry.
2. Destroy runs **Helm/workload cleanup first** (best effort if the cluster is already gone), then **`terraform destroy -auto-approve`**.
3. Review workflow **orphan scans** and the cloud console for:
   - **Azure**: leftover resource groups, public IPs, managed disks
   - **AWS**: NAT gateways, ELBv2, EBS volumes, EKS clusters still listed
   - **GCP**: forwarding rules, static IPs, orphaned disks
4. Check **billing / cost management** 24h after destroy; NAT and load balancers are the usual leaks.

## One-time setup

No cloud keys are stored in GitHub. Each cloud trusts GitHub's login token (OIDC) for one environment of this repository.

Install the tools and log in:

```bash
brew install awscli azure-cli gh gcloud-cli
gh auth login -s workflow
aws login
az login
gcloud auth login
```

Then run the script for each cloud from the repository root. Each one asks for confirmation, is safe to re-run, and saves its values to the matching GitHub environment (`aws-dev`, `azure-dev`, `gcp-dev`).

```bash
bash bootstrap/aws.sh
bash bootstrap/azure.sh
bash bootstrap/gcp.sh YOUR_GCP_PROJECT_ID
```

For another environment name, prefix with `ENV_NAME=sprint-001`.

What these create is **not** removed by the destroy workflows. The GitHub identities have broad permissions for lab use; tighten them before using this for anything real.

Then push to `main` and run **Actions → Deploy <cloud>**. The workflow ends by calling `/healthz` and `/version` on the deployed API.

The Service is `ClusterIP`, so there is no public address. With cluster credentials:

```bash
kubectl -n lab-workloads port-forward svc/lab-api 8080:80
```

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

## CI

`ci.yml` on PR/push to `main`: Python tests, Docker build, `terraform fmt -check` + `validate` per cloud, Helm lint/template, Trivy fs/config scans (non-blocking severity reporting with `exit-code: 0` for lab friendliness—tighten for production forks).

## API

- `GET /healthz` → `{"status":"ok"}`
- `GET /version` → `{"version":"...","build_sha":"..."}`

Environment variables `APP_VERSION` and `BUILD_SHA` are set from Helm at deploy time.