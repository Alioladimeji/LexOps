# variables.tf — All input variables for the LexiOps infrastructure.
# Copy terraform.tfvars.example to terraform.tfvars and fill in your values.

# ---------------------------------------------------------------------------
# Core
# ---------------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-west-1"
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod"
  }
}

variable "project" {
  description = "Project name used as a prefix for all resource names"
  type        = string
  default     = "lexiops"
}

# ---------------------------------------------------------------------------
# Networking
# ---------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC"
  type        = string
  default     = "10.40.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones to deploy into (two required for HA)"
  type        = list(string)
  default     = ["us-west-1a", "us-west-1c"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (ALB) — one per AZ"
  type        = list(string)
  default     = ["10.40.1.0/24", "10.40.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (ECS tasks) — one per AZ"
  type        = list(string)
  default     = ["10.40.10.0/24", "10.40.11.0/24"]
}

# ---------------------------------------------------------------------------
# ECS / Fargate
# ---------------------------------------------------------------------------

variable "container_image" {
  description = "ECR image URI for the ECS task definition, e.g. 123456789012.dkr.ecr.us-west-1.amazonaws.com/lexiops:abc1234"
  type        = string
  # No default — must be set explicitly so a real image tag is always provided.
}

variable "task_cpu" {
  description = "CPU units for the Fargate task (256 = 0.25 vCPU)"
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Memory for the Fargate task in MiB"
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Initial number of ECS task replicas (managed by autoscaling after first deploy)"
  type        = number
  default     = 2
}

variable "min_tasks" {
  description = "Minimum number of running ECS tasks (autoscaling floor)"
  type        = number
  default     = 2
}

variable "max_tasks" {
  description = "Maximum number of running ECS tasks (autoscaling ceiling)"
  type        = number
  default     = 6
}

# ---------------------------------------------------------------------------
# HTTPS (optional)
# ---------------------------------------------------------------------------

variable "certificate_arn" {
  description = "ACM certificate ARN for HTTPS. Leave empty to use HTTP (demo only — not for production internet-facing deployments)."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Secrets (optional)
# ---------------------------------------------------------------------------

variable "api_secret_arn" {
  description = "Secrets Manager ARN for the API key. When set, the API_KEY environment variable is injected into the container via Secrets Manager. Leave empty to disable."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Monitoring
# ---------------------------------------------------------------------------

variable "log_retention_days" {
  description = "CloudWatch log retention period in days"
  type        = number
  default     = 30
}
