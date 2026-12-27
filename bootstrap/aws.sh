#!/usr/bin/env bash
# One-time AWS setup. Usage: bash bootstrap/aws.sh   (after: aws login, gh auth login)
source "$(dirname "$0")/common.sh"

export AWS_PAGER=""
ENVIRONMENT="aws-$ENV_NAME"

need aws awscli
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)" || die "Not logged in to AWS. Run: aws login"
# Some accounts only allow their "home" region, so default to the one set at login
REGION="${AWS_REGION:-$(aws configure get region || true)}"
REGION="${REGION:-us-east-1}"
load_github
confirm "AWS account $ACCOUNT_ID, region $REGION"

BUCKET="tfstate-multicloudlab-$ACCOUNT_ID-$REGION"
TABLE="tfstate-multicloudlab-lock"
ROLE="github-actions-multicloudlab-$ENV_NAME"
PROVIDER_ARN="arn:aws:iam::$ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
ROLE_ARN="arn:aws:iam::$ACCOUNT_ID:role/$ROLE"

say "Terraform state bucket: $BUCKET"
if ! aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  if [[ "$REGION" == "us-east-1" ]]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration "LocationConstraint=$REGION" >/dev/null
  fi
fi
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

say "Terraform lock table: $TABLE"
if ! aws dynamodb describe-table --table-name "$TABLE" --region "$REGION" >/dev/null 2>&1; then
  aws dynamodb create-table --table-name "$TABLE" --region "$REGION" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST >/dev/null
  aws dynamodb wait table-exists --table-name "$TABLE" --region "$REGION"
fi

say "Trust GitHub as a login provider"
if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN" >/dev/null 2>&1; then
  aws iam create-open-id-connect-provider \
    --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com >/dev/null
fi

say "Role for GitHub Actions: $ROLE"
TRUST="$(cat <<JSON
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Federated": "$PROVIDER_ARN"},
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
        "token.actions.githubusercontent.com:sub": "$OIDC_PREFIX:environment:$ENVIRONMENT"
      }
    }
  }]
}
JSON
)"
if aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "$ROLE" --policy-document "$TRUST"
else
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document "$TRUST" >/dev/null
fi
# Broad on purpose for a lab: Terraform creates networking, IAM roles and EKS
aws iam attach-role-policy --role-name "$ROLE" --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

github_environment
github_var AWS_REGION "$REGION"
github_var AWS_DEPLOY_ROLE_ARN "$ROLE_ARN"
github_var AWS_DESTROY_ROLE_ARN "$ROLE_ARN"
github_var TF_STATE_BUCKET "$BUCKET"
github_var TF_STATE_LOCK_TABLE "$TABLE"

say "AWS setup is done."
