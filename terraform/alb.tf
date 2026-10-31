# alb.tf — Application Load Balancer, target group, and listeners.
#
# The ALB sits in the public subnets and forwards traffic to ECS tasks in
# the private subnets. Target type "ip" is required for Fargate (awsvpc mode).
#
# HTTPS configuration:
#   - Set var.certificate_arn to an ACM certificate ARN to enable HTTPS.
#   - With a certificate: HTTP redirects to HTTPS; HTTPS listener created.
#   - Without a certificate: HTTP forwards directly (demo/dev only).
#
# WARNING: HTTP-only is not appropriate for a production internet-facing
# deployment. Always configure an ACM certificate for real workloads.

resource "aws_lb" "main" {
  name               = "${var.project}-${var.environment}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  # Access logs require a dedicated S3 bucket and bucket policy.
  # Omitted here to keep the demo simple; enable for production.

  tags = { Name = "${var.project}-${var.environment}-alb" }
}

# Target group — ECS Fargate tasks register here automatically via the service
resource "aws_lb_target_group" "app" {
  name        = "${var.project}-${var.environment}-tg"
  port        = 8000
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip" # Required for Fargate with awsvpc network mode

  health_check {
    enabled             = true
    path                = "/health"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 5
    matcher             = "200"
  }

  tags = { Name = "${var.project}-${var.environment}-tg" }
}

# ---------------------------------------------------------------------------
# HTTP listener — behaviour depends on whether HTTPS is configured
# ---------------------------------------------------------------------------

# HTTP → forward (no certificate configured — demo mode)
resource "aws_lb_listener" "http_forward" {
  count = var.certificate_arn == "" ? 1 : 0

  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# HTTP → redirect to HTTPS (certificate configured)
resource "aws_lb_listener" "http_redirect" {
  count = var.certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# ---------------------------------------------------------------------------
# HTTPS listener — only created when a certificate ARN is supplied
# ---------------------------------------------------------------------------

resource "aws_lb_listener" "https" {
  count = var.certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
