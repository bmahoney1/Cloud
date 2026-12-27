#!/usr/bin/env bash
# Shared helpers for the one-time setup scripts. Every script is safe to run again.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

ENV_NAME="${ENV_NAME:-dev}"

say() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "'$1' is not installed. Run: brew install $2"; }

# New cloud identities can take a little while to become visible.
retry() {
  local attempt
  for attempt in 1 2 3 4 5 6; do
    "$@" && return 0
    echo "  not ready yet (attempt $attempt of 6), waiting 10s..."
    sleep 10
  done
  return 1
}

# Sets REPO, REPO_ID and OIDC_PREFIX (the start of the identity GitHub presents to the cloud).
load_github() {
  need gh gh
  gh auth status >/dev/null 2>&1 || die "Not logged in to GitHub. Run: gh auth login -s workflow"
  REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
  REPO_ID="$(gh api "repos/$REPO" --jq .id)"
  local owner_id prefix
  owner_id="$(gh api "repos/$REPO" --jq .owner.id)"
  prefix="$(gh api "repos/$REPO/actions/oidc/customization/sub" --jq '.sub_claim_prefix // ""' 2>/dev/null || true)"
  case "$prefix" in
    repo:*/*) OIDC_PREFIX="$prefix" ;;
    # Repositories created after 2026-07-15 include the numeric owner and repo IDs
    *) OIDC_PREFIX="repo:${REPO%%/*}@${owner_id}/${REPO##*/}@${REPO_ID}" ;;
  esac
}

confirm() {
  printf '\nThis will create setup resources in:\n  %s\n  GitHub repo %s, environment %s\n' "$1" "$REPO" "$ENVIRONMENT"
  local answer
  read -r -p "Continue? [y/N] " answer
  [[ "$answer" == "y" || "$answer" == "Y" ]] || die "Stopped. Nothing was changed."
}

# Creates the GitHub Environment: you approve each run, and only 'main' can use it.
github_environment() {
  say "GitHub environment: $ENVIRONMENT"
  local user_id
  user_id="$(gh api user --jq .id)"
  printf '{"reviewers":[{"type":"User","id":%s}],"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}' "$user_id" |
    gh api --silent -X PUT "repos/$REPO/environments/$ENVIRONMENT" --input -
  if ! gh api "repos/$REPO/environments/$ENVIRONMENT/deployment-branch-policies" --jq '.branch_policies[].name' | grep -qx main; then
    gh api --silent -X POST "repos/$REPO/environments/$ENVIRONMENT/deployment-branch-policies" -f name=main
  fi
}

github_var() {
  gh variable set "$1" --repo "$REPO" --env "$ENVIRONMENT" --body "$2" >/dev/null
  echo "  $1 = $2"
}
