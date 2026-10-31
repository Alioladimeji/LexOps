# terraform/bootstrap/ecr/main.tf
# Creates the Amazon ECR repository that stores the LexiOps container image.
#
# Run ONCE before the main infrastructure — the main Terraform stack references
# the existing repository; ECS needs an image from ECR before it can run.
#
#   cd terraform/bootstrap/ecr
#   terraform init
#   terraform apply

terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

resource "aws_ecr_repository" "app" {
  name                 = var.repository_name
  image_tag_mutability = "IMMUTABLE" # Prevents overwriting a tag once pushed

  image_scanning_configuration {
    scan_on_push = true # Detect known vulnerabilities on every push
  }

  encryption_configuration {
    encryption_type = "AES256" # Server-side encryption with AWS-managed keys
  }

  tags = {
    Project   = "lexiops"
    ManagedBy = "terraform"
    Purpose   = "container-registry"
  }
}

# Lifecycle policy:
#   1. Remove untagged images after 1 day (keeps the registry clean).
#   2. Keep only the 10 most recent tagged images (controls storage cost).
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Remove untagged images after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the 10 most recent tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v", "sha-"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = { type = "expire" }
      }
    ]
  })
}
