#!/usr/bin/env bash
# Local smoke test: build image, load into kind, install Helm chart.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLUSTER_NAME="${KIND_CLUSTER_NAME:-lab-smoke}"
IMAGE="lab-api:smoke"

if ! command -v kind >/dev/null 2>&1; then
  echo "kind is required: https://kind.sigs.k8s.io/"
  exit 1
fi
if ! command -v helm >/dev/null 2>&1; then
  echo "helm is required"
  exit 1
fi

if ! kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  kind create cluster --name "$CLUSTER_NAME"
fi

docker build -t "$IMAGE" "$ROOT/app"
kind load docker-image "$IMAGE" --name "$CLUSTER_NAME"

helm upgrade --install lab-api "$ROOT/k8s/helm/lab-api" \
  --namespace lab-workloads \
  --create-namespace \
  --set image.repository=lab-api \
  --set image.tag=smoke \
  --set image.pullPolicy=Never \
  --set env.buildSha=local-smoke \
  --wait --timeout 120s

kubectl -n lab-workloads run curl --rm -i --restart=Never --image=curlimages/curl:8.11.1 -- \
  curl -sf "http://lab-api.lab-workloads.svc/healthz"

echo "Smoke test passed."