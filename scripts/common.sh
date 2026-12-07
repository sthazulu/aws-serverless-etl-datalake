#!/usr/bin/env bash
# Shared settings. Override with environment variables, e.g. AWS_REGION=eu-west-1
set -euo pipefail

export AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_DEFAULT_REGION="$AWS_REGION"
PROJECT_NAME="${PROJECT_NAME:-orders-etl}"
STACK_NAME="${STACK_NAME:-$PROJECT_NAME}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

stack_output() {
  aws cloudformation describe-stacks --stack-name "$STACK_NAME" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text
}
