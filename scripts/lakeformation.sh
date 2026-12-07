#!/usr/bin/env bash
# Lake Formation setup in two phases.
#   ./scripts/lakeformation.sh pre    run once after deploy.sh, before the Glue job
#   ./scripts/lakeformation.sh post   run after the Glue job has created the table
#
# Prerequisite: the identity running this script is a Lake Formation administrator
# (Lake Formation console > Administrative roles and tasks). This script does not
# change the account's Lake Formation administrator settings.
source "$(dirname "$0")/common.sh"

PHASE="${1:-}"
BUCKET="$(stack_output BucketName)"
DATABASE="$(stack_output DatabaseName)"
ETL_ROLE="$(stack_output GlueJobRoleArn)"
ANALYST_ROLE="$(stack_output AnalystRoleArn)"
TABLE="orders_curated"

case "$PHASE" in
  pre)
    # Register the curated prefix so Lake Formation vends credentials for it
    aws lakeformation register-resource \
      --resource-arn "arn:aws:s3:::$BUCKET/curated" \
      --use-service-linked-role 2>&1 | grep -v AlreadyExistsException || true

    # The Glue job may create tables in the database and write to the curated location
    aws lakeformation grant-permissions \
      --principal DataLakePrincipalIdentifier="$ETL_ROLE" \
      --permissions DATA_LOCATION_ACCESS \
      --resource "{\"DataLocation\":{\"ResourceArn\":\"arn:aws:s3:::$BUCKET/curated\"}}"

    aws lakeformation grant-permissions \
      --principal DataLakePrincipalIdentifier="$ETL_ROLE" \
      --permissions CREATE_TABLE ALTER DESCRIBE \
      --resource "{\"Database\":{\"Name\":\"$DATABASE\"}}"

    # Analyst can see the database
    aws lakeformation grant-permissions \
      --principal DataLakePrincipalIdentifier="$ANALYST_ROLE" \
      --permissions DESCRIBE \
      --resource "{\"Database\":{\"Name\":\"$DATABASE\"}}"
    echo "Lake Formation pre-setup done. Now run scripts/run_etl.sh"
    ;;

  post)
    # Analyst can read every column except customer_email
    aws lakeformation grant-permissions \
      --principal DataLakePrincipalIdentifier="$ANALYST_ROLE" \
      --permissions SELECT \
      --resource "{\"TableWithColumns\":{\"DatabaseName\":\"$DATABASE\",\"Name\":\"$TABLE\",\"ColumnWildcard\":{\"ExcludedColumnNames\":[\"customer_email\"]}}}"
    echo "Granted the analyst role SELECT on $DATABASE.$TABLE (all columns except customer_email)."
    ;;

  *)
    echo "Usage: $0 pre|post" >&2
    exit 1
    ;;
esac
