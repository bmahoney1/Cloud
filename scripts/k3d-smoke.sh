#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLUSTER_NAME="${K3D_CLUSTER_NAME:-lab-smoke}"
IMAGE="lab-api:smoke"

if ! command -v k3d >/dev/null 2>&1; then
  echo "k3d is required: https://k3d.io/"
  exit 1
fi

if ! k3d cluster list 2>/dev/null | awk '{print $1}' | grep -qx "$CLUSTER_NAME"; then
  k3d cluster create "$CLUSTER_NAME" --agents 1
fi

docker build -t "$IMAGE" "$ROOT/app"
k3d image import "$IMAGE" -c "$CLUSTER_NAME"

helm upgrade --install lab-api "$ROOT/k8s/helm/lab-api" \
  --namespace lab-workloads \
  --create-namespace \
  --set image.repository=lab-api \
  --set image.tag=smoke \
  --set image.pullPolicy=Never \
  --wait --timeout 120s

kubectl -n lab-workloads run curl --rm -i --restart=Never --image=curlimages/curl:8.11.1 -- \
  curl -sf "http://lab-api.lab-workloads.svc/healthz"

echo "k3d smoke test passed."