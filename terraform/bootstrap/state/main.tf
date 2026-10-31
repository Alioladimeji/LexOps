# terraform/bootstrap/state/main.tf
# Creates the S3 bucket used to store Terraform state for the main stack.
#
# Run ONCE before the main infrastructure:
#   cd terraform/bootstrap/state
#   terraform init
#   terraform apply
#
# Then copy the state_bucket_name output value into the backend "s3" block
# in terraform/main.tf.

terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
  # The state bootstrap stores its own state locally (terraform.tfstate in this
  # directory). Commit the bootstrap state file or record the bucket name elsewhere.
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

# Random suffix ensures the globally unique bucket name does not collide with
# other accounts or previous deployments.
resource "random_id" "suffix" {
  byte_length = 4
}

# ---------------------------------------------------------------------------
# S3 state bucket
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "state" {
  bucket = "lexiops-tfstate-${data.aws_caller_identity.current.account_id}-${random_id.suffix.hex}"

  # Prevent accidental deletion of the state bucket (would break all Terraform runs)
  lifecycle {
    prevent_destroy = false
  }

  tags = {
    Project   = "lexiops"
    ManagedBy = "terraform"
    Purpose   = "terraform-state"
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
