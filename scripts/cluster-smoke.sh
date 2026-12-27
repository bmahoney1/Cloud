#!/usr/bin/env bash
# Call the deployed API through a temporary port-forward (the Service has no public address).
set -euo pipefail

kubectl -n lab-workloads port-forward svc/lab-api 8080:80 >/dev/null &
PF_PID=$!
trap 'kill "$PF_PID" 2>/dev/null || true' EXIT

for path in healthz version; do
  curl -fsS --retry 10 --retry-delay 2 --retry-connrefused "http://127.0.0.1:8080/$path"
  echo
done
