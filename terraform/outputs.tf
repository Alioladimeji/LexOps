# outputs.tf — Values exported after a successful terraform apply.
# Use these to configure the GitHub Actions repository variables and
# to verify the deployed infrastructure.

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer — point your domain here"
  value       = aws_lb.main.dns_name
}

output "alb_zone_id" {
  description = "Route 53 hosted zone ID for the ALB (for alias records)"
  value       = aws_lb.main.zone_id
}

output "api_url" {
  description = "Application URL (HTTP unless a certificate ARN was supplied)"
  value       = "http://${aws_lb.main.dns_name}"
}

output "ecs_cluster_name" {
  description = "ECS cluster name — use in GitHub Actions ECS_CLUSTER variable"
  value       = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  description = "ECS service name — use in GitHub Actions ECS_SERVICE variable"
  value       = aws_ecs_service.app.name
}

output "ecs_task_family" {
  description = "ECS task definition family — use in GitHub Actions ECS_TASK_FAMILY variable"
  value       = aws_ecs_task_definition.app.family
}

output "container_name" {
  description = "Container name within the task definition — use in GitHub Actions ECS_CONTAINER_NAME variable"
  value       = "${var.project}-app"
}

output "dynamodb_table_name" {
  description = "DynamoDB table name"
  value       = aws_dynamodb_table.operations.name
}

output "dynamodb_table_arn" {
  description = "DynamoDB table ARN"
  value       = aws_dynamodb_table.operations.arn
}

output "cloudwatch_log_group" {
  description = "CloudWatch log group for ECS task logs"
  value       = aws_cloudwatch_log_group.ecs.name
}

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "private_subnet_ids" {
  description = "Private subnet IDs hosting ECS Fargate tasks"
  value       = aws_subnet.private[*].id
}

output "public_subnet_ids" {
  description = "Public subnet IDs hosting the Application Load Balancer"
  value       = aws_subnet.public[*].id
}
