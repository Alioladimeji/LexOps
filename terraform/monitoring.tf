# monitoring.tf — CloudWatch log group and operational alarms.
#
# Container Insights (enabled in ecs.tf) publishes additional ECS metrics
# to CloudWatch automatically. These alarms operate on those metrics.
#
# To investigate an application issue:
#   1. Open the log group below in CloudWatch Logs Insights.
#   2. Filter by the task's log stream (prefix: ecs/<task-id>).
#   3. Check the ECS CPU/memory metric graphs in the ECS console.
#   4. If the ALB alarm fired, check target group health in the EC2 console.

# ---------------------------------------------------------------------------
# Log group
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${var.project}-${var.environment}"
  retention_in_days = var.log_retention_days
}

# ---------------------------------------------------------------------------
# Alarms
# ---------------------------------------------------------------------------

# Fires when ECS service average CPU exceeds 80% — indicates sustained load
# above the autoscaling target, or tasks that are not scaling fast enough.
resource "aws_cloudwatch_metric_alarm" "ecs_cpu_high" {
  alarm_name          = "${var.project}-${var.environment}-ecs-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = 60
  statistic           = "Average"
  threshold           = 80

  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = aws_ecs_service.app.name
  }

  alarm_description  = "ECS service average CPU has exceeded 80% for 2 consecutive minutes"
  treat_missing_data = "notBreaching"
}

# Fires when one or more ALB targets report as unhealthy — indicates failing
# health checks, which means tasks are either starting, crashing or overloaded.
resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_targets" {
  alarm_name          = "${var.project}-${var.environment}-alb-unhealthy-targets"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "UnHealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Maximum"
  threshold           = 0

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
    TargetGroup  = aws_lb_target_group.app.arn_suffix
  }

  alarm_description  = "One or more ALB targets are failing health checks"
  treat_missing_data = "notBreaching"
}
