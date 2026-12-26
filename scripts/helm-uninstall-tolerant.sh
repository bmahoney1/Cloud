#!/usr/bin/env bash
# Best-effort Helm uninstall when cluster may already be deleted (destroy idempotency).
set -euo pipefail

RELEASE="${1:-lab-api}"
NAMESPACE="${2:-lab-workloads}"

if ! command -v helm >/dev/null 2>&1; then
  echo "helm not installed; skipping workload cleanup"
  exit 0
fi

if ! kubectl cluster-info >/dev/null 2>&1; then
  echo "Kubernetes API unreachable; skipping Helm cleanup"
  exit 0
fi

helm uninstall "$RELEASE" -n "$NAMESPACE" 2>/dev/null || true
kubectl delete namespace "$NAMESPACE" --ignore-not-found --timeout=120s 2>/dev/null || true
echo "Workload cleanup step finished (tolerant)."