#!/usr/bin/env bash
# Delete everything this project created. Asks before deleting.
source "$(dirname "$0")/common.sh"

read -r -p "Delete stack '$STACK_NAME' in $AWS_REGION and empty its bucket? [y/N] " ANSWER
[ "$ANSWER" = "y" ] || { echo "Cancelled."; exit 0; }

BUCKET="$(stack_output BucketName)"
aws lakeformation deregister-resource --resource-arn "arn:aws:s3:::$BUCKET/curated" 2>/dev/null || true
aws s3 rm "s3://$BUCKET" --recursive
aws cloudformation delete-stack --stack-name "$STACK_NAME"
aws cloudformation wait stack-delete-complete --stack-name "$STACK_NAME"
echo "Deleted."
