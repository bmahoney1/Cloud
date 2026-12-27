#!/usr/bin/env bash
# Safe local/CI wrapper: require literal DESTROY before terraform destroy.
set -euo pipefail

CLOUD="${1:-}"
ENV_NAME="${2:-}"
CONFIRM="${3:-}"

if [[ -z "$CLOUD" || -z "$ENV_NAME" ]]; then
  echo "Usage: $0 <azure|aws|gcp> <env> [DESTROY] [terraform init args...]"
  echo "Pass DESTROY as third argument to skip interactive prompt."
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$ROOT/infra/$CLOUD"

if [[ ! -d "$TF_DIR" ]]; then
  echo "Unknown cloud: $CLOUD"
  exit 1
fi

if [[ "$CONFIRM" != "DESTROY" ]]; then
  echo "This will destroy ALL Terraform-managed resources for $CLOUD env=$ENV_NAME."
  read -r -p "Type DESTROY to continue: " answer
  if [[ "$answer" != "DESTROY" ]]; then
    echo "Aborted."
    exit 1
  fi
fi

cd "$TF_DIR"
# Backend settings are not in code; pass them after DESTROY, e.g. -backend-config="bucket=..."
terraform init -input=false -reconfigure "${@:4}"
terraform destroy -auto-approve -var="env=${ENV_NAME}"