# iam.tf — IAM roles and policies for ECS.
#
# Two roles are created with distinct responsibilities:
#
#   Execution role  — used by the ECS AGENT (not the container) to:
#                     • pull the container image from ECR
#                     • write logs to CloudWatch
#                     • retrieve secrets from Secrets Manager
#
#   Task role       — assumed by the RUNNING CONTAINER to:
#                     • read and write the DynamoDB operations table
#
# Least-privilege principle: the task role has only the three DynamoDB actions
# the application actually uses, restricted to the specific table ARN.
# No wildcard actions or resources.

# ---------------------------------------------------------------------------
# ECS Task Execution Role
# ---------------------------------------------------------------------------

resource "aws_iam_role" "ecs_task_execution" {
  name = "${var.project}-${var.environment}-ecs-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# AWS-managed policy covering ECR image pulls and CloudWatch Logs writes
resource "aws_iam_role_policy_attachment" "ecs_task_execution_managed" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Additional Secrets Manager permission — scoped to the specific secret ARN only.
# Only created when an API secret ARN is configured.
resource "aws_iam_role_policy" "ecs_task_execution_secrets" {
  count = var.api_secret_arn != "" ? 1 : 0

  name = "${var.project}-${var.environment}-execution-secrets"
  role = aws_iam_role.ecs_task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [var.api_secret_arn]
    }]
  })
}

# ---------------------------------------------------------------------------
# ECS Application Task Role
# ---------------------------------------------------------------------------

resource "aws_iam_role" "ecs_task" {
  name = "${var.project}-${var.environment}-ecs-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Least-privilege DynamoDB access — only the three operations the app needs
resource "aws_iam_role_policy" "ecs_task_dynamodb" {
  name = "${var.project}-${var.environment}-task-dynamodb"
  role = aws_iam_role.ecs_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "dynamodb:DescribeTable",
        "dynamodb:GetItem",
        "dynamodb:PutItem"
      ]
      # Restricted to the specific table — no wildcard resources
      Resource = [aws_dynamodb_table.operations.arn]
    }]
  })
}
