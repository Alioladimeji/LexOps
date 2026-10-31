# ecs.tf — ECS cluster, task definition, service and autoscaling.
#
# All ECS-related resources live here so the deployment unit is easy to
# understand as a whole.
#
# Autoscaling note:
#   This configuration scales ECS TASKS (Fargate), not EC2 instances.
#   Fargate is serverless — AWS provisions the underlying compute automatically.
#   Application Auto Scaling adjusts the desired task count based on CPU load.
#   When CPU exceeds 60%, ECS launches additional tasks (up to max_tasks).
#   When CPU falls, ECS terminates tasks (down to min_tasks).
#   This is fundamentally different from EC2 Auto Scaling Groups, which manage
#   the underlying virtual machine fleet.

# ---------------------------------------------------------------------------
# ECS Cluster
# ---------------------------------------------------------------------------

resource "aws_ecs_cluster" "main" {
  name = "${var.project}-${var.environment}"

  # Container Insights enables enhanced metrics and logs in CloudWatch.
  # Additional cost: approximately $0.50 per task per month.
  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# ---------------------------------------------------------------------------
# Task Definition
# ---------------------------------------------------------------------------

resource "aws_ecs_task_definition" "app" {
  family                   = "${var.project}-${var.environment}"
  network_mode             = "awsvpc" # Required for Fargate
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.task_cpu    # 256 = 0.25 vCPU
  memory                   = var.task_memory # MiB
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "${var.project}-app"
      image     = var.container_image
      essential = true

      portMappings = [{
        containerPort = 8000
        protocol      = "tcp"
      }]

      # Non-sensitive configuration passed as environment variables
      environment = [
        { name = "AWS_REGION", value = var.aws_region },
        { name = "DYNAMODB_TABLE", value = aws_dynamodb_table.operations.name }
      ]

      # API key injected from Secrets Manager — never stored in plaintext.
      # ECS retrieves the secret value at task launch time using the execution role.
      # The container sees it as a plain environment variable; the ARN never
      # appears in application code or container definitions as a value.
      secrets = var.api_secret_arn != "" ? [
        { name = "API_KEY", valueFrom = var.api_secret_arn }
      ] : []

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "ecs"
        }
      }

      # Container-level health check — independent of the ALB target group check.
      # Allows ECS to detect unhealthy tasks before the ALB notices.
      healthCheck = {
        command     = ["CMD-SHELL", "curl -sf http://localhost:8000/health || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 60
      }
    }
  ])
}

# ---------------------------------------------------------------------------
# ECS Service
# ---------------------------------------------------------------------------

resource "aws_ecs_service" "app" {
  name            = "${var.project}-${var.environment}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.desired_count

  launch_type = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false # Tasks must not be publicly reachable
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "${var.project}-app"
    container_port   = 8000
  }

  # Circuit breaker: if a new deployment fails (tasks never reach RUNNING),
  # ECS automatically rolls back to the last healthy task definition revision.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  # 200% max allows new tasks to start before old tasks are stopped.
  # 100% min ensures at least the current desired count is always healthy.
  deployment_maximum_percent         = 200
  deployment_minimum_healthy_percent = 100

  # The service depends on the ALB and IAM role being ready first.
  depends_on = [
    aws_lb.main,
    aws_lb_target_group.app,
    aws_iam_role_policy_attachment.ecs_task_execution_managed,
  ]

  # Ignore desired_count changes in Terraform — autoscaling manages this at runtime.
  # Without this, terraform apply would reset the task count after autoscaling acts.
  lifecycle {
    ignore_changes = [desired_count]
  }
}

# ---------------------------------------------------------------------------
# Autoscaling
# ---------------------------------------------------------------------------

# Register the ECS service as an Application Auto Scaling target
resource "aws_appautoscaling_target" "ecs" {
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.app.name}"
  min_capacity       = var.min_tasks
  max_capacity       = var.max_tasks
}

# Target tracking policy: keep average CPU near 60%.
# When CPU rises above 60%, Auto Scaling adds tasks.
# When CPU falls, it removes tasks after the scale-in cooldown.
resource "aws_appautoscaling_policy" "ecs_cpu" {
  name               = "${var.project}-${var.environment}-cpu-scaling"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.ecs.service_namespace
  scalable_dimension = aws_appautoscaling_target.ecs.scalable_dimension
  resource_id        = aws_appautoscaling_target.ecs.resource_id

  target_tracking_scaling_policy_configuration {
    target_value = 60.0 # Target CPU utilisation percentage

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }

    scale_out_cooldown = 60  # Seconds to wait before scaling out again
    scale_in_cooldown  = 120 # Longer cooldown prevents rapid scale-in flapping
  }
}
