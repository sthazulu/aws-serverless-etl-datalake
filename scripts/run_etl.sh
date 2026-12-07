#!/usr/bin/env bash
# Start the Glue job and wait for it to finish.
source "$(dirname "$0")/common.sh"

JOB="$(stack_output GlueJobName)"
RUN_ID="$(aws glue start-job-run --job-name "$JOB" --query JobRunId --output text)"
echo "Started $JOB run $RUN_ID"

while true; do
  STATE="$(aws glue get-job-run --job-name "$JOB" --run-id "$RUN_ID" --query JobRun.JobRunState --output text)"
  echo "  state: $STATE"
  case "$STATE" in
    SUCCEEDED) break ;;
    FAILED|ERROR|TIMEOUT|STOPPED)
      aws glue get-job-run --job-name "$JOB" --run-id "$RUN_ID" --query JobRun.ErrorMessage --output text
      exit 1 ;;
  esac
  sleep 20
done
echo "Job finished. Next: scripts/lakeformation.sh post"
