# data.tf — Data sources and DynamoDB table.

# ---------------------------------------------------------------------------
# Data sources
# ---------------------------------------------------------------------------

# Used for resource ARN construction and ECR repository references
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ---------------------------------------------------------------------------
# DynamoDB — operational records table
# ---------------------------------------------------------------------------

resource "aws_dynamodb_table" "operations" {
  name         = "${var.project}-operations-${var.environment}"
  billing_mode = "PAY_PER_REQUEST" # On-demand; no capacity planning required
  hash_key     = "operation_id"

  attribute {
    name = "operation_id"
    type = "S"
  }

  # Encryption at rest using AWS-managed keys
  server_side_encryption {
    enabled = true
  }

  # Point-in-time recovery allows restoring the table to any second in the
  # last 35 days — useful for accidental write or delete recovery
  point_in_time_recovery {
    enabled = true
  }

  # Deletion protection prevents the table from being destroyed by a
  # terraform destroy in production. Set to false for dev/staging cleanup.
  deletion_protection_enabled = var.environment == "prod" ? true : false

  tags = { Name = "${var.project}-operations-${var.environment}" }
}
