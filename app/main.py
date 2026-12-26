"""Minimal lab API: health and version for multi-cloud Kubernetes deployments."""

import os

from fastapi import FastAPI

APP_VERSION = os.environ.get("APP_VERSION", "dev")
BUILD_SHA = os.environ.get("BUILD_SHA", "local")

app = FastAPI(title="multi-cloud-lab-api", version=APP_VERSION)


@app.get("/healthz")
def healthz() -> dict[str, str]:
    """Liveness/readiness style health check."""
    return {"status": "ok"}


@app.get("/version")
def version() -> dict[str, str]:
    """Build identity for verifying rollouts across clouds."""
    return {"version": APP_VERSION, "build_sha": BUILD_SHA}