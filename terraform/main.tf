# main.tf — Terraform settings block and remote state backend.
# AWS resources live in their own files, grouped by concern:
#   network.tf    VPC, subnets, IGW, NAT, route tables
#   security.tf   ALB and ECS security groups
#   alb.tf        Application Load Balancer, target group, listeners
#   iam.tf        ECS execution and task roles
#   data.tf       DynamoDB table
#   ecs.tf        cluster, task definition, service, autoscaling
#   monitoring.tf CloudWatch log group and alarms
#   outputs.tf    exported values
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state backend.
  # Replace REPLACE_WITH_YOUR_STATE_BUCKET with the bucket created by
  # terraform/bootstrap/state (see README "Terraform state management").
  # Validate locally without S3 using: terraform init -backend=false
  #
  # State locking: for Terraform >= 1.10 use `use_lockfile = true` (S3 native
  # locking). For earlier versions, create a DynamoDB lock table and set
  # `dynamodb_table = "lexiops-tf-locks"` instead.
  backend "s3" {
    bucket       = "lexiops-tfstate-856480643393-d517ff55"
    key          = "lexiops/dev/terraform.tfstate"
    region       = "us-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
