#!/usr/bin/env bash
# One-time GCP setup. Usage: bash bootstrap/gcp.sh YOUR_PROJECT_ID   (after: gcloud auth login, gh auth login)
source "$(dirname "$0")/common.sh"

REGION="${GCP_REGION:-us-central1}"
ZONE="${GCP_ZONE:-us-central1-a}"
ENVIRONMENT="gcp-$ENV_NAME"
PROJECT="${1:-}"

need gcloud gcloud-cli
[[ -n "$PROJECT" ]] || die "Pass your project ID: bash bootstrap/gcp.sh YOUR_PROJECT_ID  (list them with: gcloud projects list)"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')" ||
  die "Cannot read project '$PROJECT'. Check the ID and run: gcloud auth login"
load_github
confirm "GCP project $PROJECT, region $REGION, zone $ZONE"

say "Turning on the Google APIs this project uses"
gcloud services enable --project "$PROJECT" \
  container.googleapis.com compute.googleapis.com artifactregistry.googleapis.com \
  iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com \
  cloudresourcemanager.googleapis.com serviceusage.googleapis.com storage.googleapis.com ||
  die "Could not enable APIs. Make sure billing is enabled for this project."

BUCKET="$PROJECT-tfstate"
say "Terraform state bucket: $BUCKET"
gcloud storage buckets describe "gs://$BUCKET" >/dev/null 2>&1 ||
  gcloud storage buckets create "gs://$BUCKET" --project "$PROJECT" --location "$REGION" \
    --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update "gs://$BUCKET" --versioning

DEPLOY_SA="github-deploy-$ENV_NAME@$PROJECT.iam.gserviceaccount.com"
NODE_SA="gke-nodes-$ENV_NAME@$PROJECT.iam.gserviceaccount.com"

say "Service accounts"
for email in "$DEPLOY_SA" "$NODE_SA"; do
  gcloud iam service-accounts describe "$email" --project "$PROJECT" >/dev/null 2>&1 ||
    gcloud iam service-accounts create "${email%%@*}" --project "$PROJECT"
done

say "Trust GitHub as a login provider"
gcloud iam workload-identity-pools describe github --project "$PROJECT" --location global >/dev/null 2>&1 ||
  gcloud iam workload-identity-pools create github --project "$PROJECT" --location global \
    --display-name "GitHub Actions"
gcloud iam workload-identity-pools providers describe github --workload-identity-pool github \
  --project "$PROJECT" --location global >/dev/null 2>&1 ||
  gcloud iam workload-identity-pools providers create-oidc github --workload-identity-pool github \
    --project "$PROJECT" --location global \
    --issuer-uri https://token.actions.githubusercontent.com \
    --attribute-mapping "google.subject=assertion.sub,attribute.repository=assertion.repository" \
    --attribute-condition "assertion.repository_id == '$REPO_ID'"

say "Permissions"
grant() { # service account email, role
  retry gcloud projects add-iam-policy-binding "$PROJECT" --member "serviceAccount:$1" \
    --role "$2" --condition=None --quiet >/dev/null
}
for role in roles/container.admin roles/artifactregistry.admin roles/iam.serviceAccountAdmin \
  roles/iam.serviceAccountUser roles/compute.viewer; do
  grant "$DEPLOY_SA" "$role"
done
grant "$NODE_SA" roles/container.defaultNodeServiceAccount
grant "$NODE_SA" roles/artifactregistry.reader
retry gcloud storage buckets add-iam-policy-binding "gs://$BUCKET" \
  --member "serviceAccount:$DEPLOY_SA" --role roles/storage.objectAdmin >/dev/null

POOL="projects/$PROJECT_NUMBER/locations/global/workloadIdentityPools/github"
retry gcloud iam service-accounts add-iam-policy-binding "$DEPLOY_SA" --project "$PROJECT" \
  --role roles/iam.workloadIdentityUser \
  --member "principal://iam.googleapis.com/$POOL/subject/$OIDC_PREFIX:environment:$ENVIRONMENT" >/dev/null

github_environment
github_var GCP_PROJECT_ID "$PROJECT"
github_var GCP_REGION "$REGION"
github_var GCP_ZONE "$ZONE"
github_var GCP_WORKLOAD_IDENTITY_PROVIDER "$POOL/providers/github"
github_var GCP_SERVICE_ACCOUNT "$DEPLOY_SA"
github_var GCP_NODE_SERVICE_ACCOUNT "$NODE_SA"
github_var TF_STATE_BUCKET "$BUCKET"

say "GCP setup is done."
