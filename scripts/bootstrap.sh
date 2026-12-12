#!/usr/bin/env bash
# Step 1: verify LabRole, create the Terraform state bucket and lock table, and a $10 budget.
# Usage: ./scripts/bootstrap.sh [email-for-budget-alerts]
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_REGION=us-east-1 AWS_PAGER=""

aws iam get-role --role-name LabRole --query 'Role.Arn' --output text
ACCOUNT=$(aws sts get-caller-identity --query Account --output text | tr -d '\r')
BUCKET="shopops-tfstate-$ACCOUNT"
TABLE="shopops-tf-lock"

if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  aws s3api create-bucket --bucket "$BUCKET"
fi
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

if ! aws dynamodb describe-table --table-name "$TABLE" >/dev/null 2>&1; then
  aws dynamodb create-table --table-name "$TABLE" --billing-mode PAY_PER_REQUEST \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH >/dev/null
  aws dynamodb wait table-exists --table-name "$TABLE"
fi

cat > terraform/backend.hcl <<EOT
bucket         = "$BUCKET"
key            = "shopops/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "$TABLE"
encrypt        = true
EOT

if [ -n "${1:-}" ]; then
  NOTIFY="[{\"Notification\":{\"NotificationType\":\"ACTUAL\",\"ComparisonOperator\":\"GREATER_THAN\",\"Threshold\":80},\"Subscribers\":[{\"SubscriptionType\":\"EMAIL\",\"Address\":\"$1\"}]}]"
  aws budgets create-budget --account-id "$ACCOUNT" \
    --budget '{"BudgetName":"shopops-10usd","BudgetLimit":{"Amount":"10","Unit":"USD"},"TimeUnit":"MONTHLY","BudgetType":"COST"}' \
    --notifications-with-subscribers "$NOTIFY" \
    || echo "WARNING: budget not created (already exists, or blocked by the Learner Lab)."
fi

echo "Done. State bucket: $BUCKET"
