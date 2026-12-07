#!/usr/bin/env bash
# Create the stack, then upload the Glue script and the sample data.
source "$(dirname "$0")/common.sh"

aws cloudformation deploy \
  --stack-name "$STACK_NAME" \
  --template-file "$ROOT_DIR/template.yaml" \
  --parameter-overrides ProjectName="$PROJECT_NAME" \
  --capabilities CAPABILITY_NAMED_IAM

BUCKET="$(stack_output BucketName)"
aws s3 cp "$ROOT_DIR/glue/etl_job.py" "s3://$BUCKET/scripts/etl_job.py"
aws s3 cp "$ROOT_DIR/data/sample_orders.csv" "s3://$BUCKET/raw/orders/sample_orders.csv"

echo "Deployed. Bucket: $BUCKET"
