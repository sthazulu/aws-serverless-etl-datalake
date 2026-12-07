"""AWS Glue (PySpark) job: raw CSV orders -> cleaned, partitioned Parquet.

Steps
1. Read raw CSV from S3.
2. Standardise types and text.
3. Split rows into valid and rejected (rejected rows are written to S3, not dropped silently).
4. Remove duplicate order_id values.
5. Add total_amount and order_month.
6. Fail the job if no valid rows remain.
7. Write Parquet partitioned by order_month and update the Glue Data Catalog table.
"""
import sys

from awsglue.context import GlueContext
from awsglue.dynamicframe import DynamicFrame
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import functions as F

args = getResolvedOptions(
    sys.argv,
    ["JOB_NAME", "source_path", "target_path", "rejected_path", "database", "table"],
)

sc = SparkContext()
glue_context = GlueContext(sc)
spark = glue_context.spark_session
job = Job(glue_context)
job.init(args["JOB_NAME"], args)

# 1. Read raw data (everything as string, so bad values do not break the read)
raw = (
    spark.read.option("header", True)
    .option("inferSchema", False)
    .csv(args["source_path"])
)
raw_count = raw.count()

# 2. Standardise types and text. Values that cannot be cast become null.
typed = (
    raw.select(
        F.trim("order_id").alias("order_id"),
        F.trim("customer_id").alias("customer_id"),
        F.lower(F.trim("customer_email")).alias("customer_email"),
        F.upper(F.trim("country")).alias("country"),
        F.lower(F.trim("product")).alias("product"),
        F.col("quantity").cast("int").alias("quantity"),
        F.col("unit_price").cast("double").alias("unit_price"),
        F.to_date("order_date", "yyyy-MM-dd").alias("order_date"),
    )
)

# 3. Split valid and rejected rows
is_valid = (
    F.col("order_id").isNotNull()
    & (F.col("order_id") != "")
    & F.col("quantity").isNotNull()
    & (F.col("quantity") > 0)
    & F.col("unit_price").isNotNull()
    & (F.col("unit_price") >= 0)
    & F.col("order_date").isNotNull()
)
valid = typed.filter(is_valid)
rejected = typed.filter(~is_valid)

# 4. Deduplicate on order_id (keep the first row seen)
deduped = valid.dropDuplicates(["order_id"])

# 5. Derived columns
curated = (
    deduped.withColumn("total_amount", F.round(F.col("quantity") * F.col("unit_price"), 2))
    .withColumn("order_month", F.date_format("order_date", "yyyy-MM"))
)

curated_count = curated.count()
rejected_count = rejected.count()
duplicate_count = valid.count() - curated_count
print(f"raw={raw_count} curated={curated_count} rejected={rejected_count} duplicates_removed={duplicate_count}")

# 6. Basic data quality gate
if curated_count == 0:
    raise RuntimeError("Data quality check failed: no valid rows after cleaning")

# Rejected rows are kept for inspection
if rejected_count > 0:
    rejected.write.mode("overwrite").option("header", True).csv(args["rejected_path"])

# 7. Write Parquet and update the Data Catalog. The target prefix is purged first
# so the job can be re-run without duplicating data.
glue_context.purge_s3_path(args["target_path"], {"retentionPeriod": 0})

sink = glue_context.getSink(
    connection_type="s3",
    path=args["target_path"],
    enableUpdateCatalog=True,
    updateBehavior="UPDATE_IN_DATABASE",
    partitionKeys=["order_month"],
)
sink.setFormat("glueparquet", compression="snappy")
sink.setCatalogInfo(catalogDatabase=args["database"], catalogTableName=args["table"])
sink.writeFrame(DynamicFrame.fromDF(curated, glue_context, "curated"))

job.commit()
