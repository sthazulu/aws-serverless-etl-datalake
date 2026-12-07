# Serverless ETL Data Lake on AWS (S3, Glue, Lake Formation, Athena)

A small end-to-end data engineering project. Raw order data lands in S3, an AWS Glue (PySpark) job cleans it and writes partitioned Parquet, the Glue Data Catalog exposes it as a table, Lake Formation controls who can read which columns, and Athena runs the analytics queries.

## Architecture

```mermaid
flowchart LR
    A[Raw CSV<br/>s3://.../raw/orders/] --> B[AWS Glue job<br/>PySpark: clean, dedupe, validate]
    B --> C[Curated Parquet<br/>partitioned by order_month]
    B --> R[Rejected rows<br/>s3://.../rejected/orders/]
    B --> D[Glue Data Catalog<br/>orders_curated]
    C --- E[Lake Formation<br/>column-level permissions]
    D --- E
    E --> F[Athena workgroup<br/>SQL analytics]
```

## What the project demonstrates

- **Ingestion layout:** `raw/`, `curated/`, `rejected/`, `scripts/` and `athena-results/` prefixes in one encrypted, non-public S3 bucket.
- **Transformation (Glue 4.0, PySpark):** type casting, trimming and normalising text, validation rules, de-duplication on `order_id`, derived columns (`total_amount`, `order_month`).
- **Data quality:** invalid rows are written to `rejected/` instead of being dropped silently, and the job fails if no valid rows remain.
- **Storage:** Snappy-compressed Parquet partitioned by `order_month`, registered in the Glue Data Catalog by the job itself.
- **Governance:** the curated location is registered with Lake Formation. The ETL role gets write access. An analyst role can query every column except `customer_email`.
- **Analytics:** Athena workgroup with enforced result location and the queries in `sql/analytics.sql`.
- **Infrastructure as code:** one CloudFormation template (`template.yaml`) and small shell scripts.

## Repository layout

```
template.yaml               CloudFormation: bucket, Glue database, Glue job, IAM roles, Athena workgroup
glue/etl_job.py             The PySpark ETL job
data/generate_sample_data.py  Generates data/sample_orders.csv (304 rows, 4 deliberately bad)
data/sample_orders.csv      Sample input
sql/analytics.sql           Athena queries
scripts/deploy.sh           Create the stack, upload the job script and the data
scripts/lakeformation.sh    Lake Formation setup (pre = before the job, post = after)
scripts/run_etl.sh          Start the Glue job and wait for it
scripts/cleanup.sh          Delete everything
```

## Input data

`data/sample_orders.csv` has 304 rows: 300 good orders plus one duplicate `order_id`, one negative quantity, one missing `order_id` and one unparseable date. Based on those rules, the job is expected to produce 300 curated rows, reject 3 and remove 1 duplicate. The job prints these counts in its log (`raw=... curated=... rejected=... duplicates_removed=...`).

## How to run it

Requirements: AWS CLI configured for an account you can use, and permission to create the resources above. Region defaults to `us-east-1` (`export AWS_REGION=...` to change it). Lake Formation steps need the calling identity to be a Lake Formation administrator.

```bash
./scripts/deploy.sh                 # 1. infrastructure + upload script and data
./scripts/lakeformation.sh pre      # 2. register the curated location, grant the ETL role access
./scripts/run_etl.sh                # 3. run the Glue job (about 2-3 minutes)
./scripts/lakeformation.sh post     # 4. grant the analyst role column-limited SELECT
```

Then open Athena, choose the workgroup `orders-etl-wg` and run the queries in `sql/analytics.sql`.

To see the column-level security, assume the analyst role (`orders-etl-analyst-role`, ARN in the stack outputs) and run query 4. It returns an error for `customer_email`, while selecting any other column works.

Clean up when finished:

```bash
./scripts/cleanup.sh
```

## Design notes

- **Why strings first:** the job reads all CSV columns as strings and casts them afterwards. A bad value then becomes a null that the validation rules catch, and it does not fail the read.
- **Why rejected rows are kept:** a pipeline that drops bad rows silently makes it hard to trust the numbers. Keeping them lets you see what was wrong.
- **Re-runnable:** the job purges the curated prefix before writing, so running it twice gives the same result.
- **Lake Formation scope:** only the `curated/` prefix is registered. Raw data stays under normal IAM control and is only readable by the Glue job role.
- **Cost:** two G.1X Glue workers for a few minutes, a few KB in S3 and a handful of Athena queries. Run `cleanup.sh` afterwards.

## Status

The CloudFormation template passes `aws cloudformation validate-template`, the shell scripts pass `bash -n`, and the Python files compile. The Glue job and the Lake Formation steps have not yet been run end to end in an AWS account, so the expected row counts above come from applying the same rules to the CSV locally, not from a Glue run.

## Possible extensions

- Add a Glue crawler or workflow trigger and an EventBridge schedule.
- Add an Iceberg table instead of plain Parquet for upserts.
- Add unit tests for the transformation logic using a local Spark session.
