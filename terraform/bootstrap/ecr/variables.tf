variable "aws_region" {
  description = "AWS region for the ECR repository"
  type        = string
  default     = "us-west-1"
}

variable "repository_name" {
  description = "ECR repository name"
  type        = string
  default     = "lexiops"
}
