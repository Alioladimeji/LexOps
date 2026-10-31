# security.tf — Security groups for the ALB and ECS tasks.
#
# The ECS container port (8000) is never reachable directly from the internet.
# Traffic flows: Internet → ALB (port 80/443) → ECS tasks (port 8000).
#
# Cross-group references create a circular dependency when inline rules are used,
# so rules are defined with separate aws_security_group_rule resources instead.

# ---------------------------------------------------------------------------
# Security group skeletons (no rules inline)
# ---------------------------------------------------------------------------

resource "aws_security_group" "alb" {
  name        = "${var.project}-${var.environment}-alb-sg"
  description = "Controls inbound internet traffic to the Application Load Balancer"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project}-${var.environment}-alb-sg" }
}

resource "aws_security_group" "ecs" {
  name        = "${var.project}-${var.environment}-ecs-sg"
  description = "Controls traffic to ECS Fargate tasks - inbound from ALB only"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project}-${var.environment}-ecs-sg" }
}

# ---------------------------------------------------------------------------
# ALB rules
# ---------------------------------------------------------------------------

resource "aws_security_group_rule" "alb_inbound_http" {
  security_group_id = aws_security_group.alb.id
  type              = "ingress"
  description       = "HTTP from internet"
  from_port         = 80
  to_port           = 80
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
}

resource "aws_security_group_rule" "alb_inbound_https" {
  security_group_id = aws_security_group.alb.id
  type              = "ingress"
  description       = "HTTPS from internet"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
}

# Outbound from ALB restricted to ECS on port 8000 only
resource "aws_security_group_rule" "alb_outbound_ecs" {
  security_group_id        = aws_security_group.alb.id
  type                     = "egress"
  description              = "Forward traffic to ECS tasks on port 8000"
  from_port                = 8000
  to_port                  = 8000
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.ecs.id
}

# ---------------------------------------------------------------------------
# ECS rules
# ---------------------------------------------------------------------------

# Inbound: only from the ALB security group
resource "aws_security_group_rule" "ecs_inbound_alb" {
  security_group_id        = aws_security_group.ecs.id
  type                     = "ingress"
  description              = "Application traffic from ALB"
  from_port                = 8000
  to_port                  = 8000
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.alb.id
}

# Outbound HTTPS — required for ECR image pulls, DynamoDB, CloudWatch and
# Secrets Manager API calls (all use HTTPS on port 443)
resource "aws_security_group_rule" "ecs_outbound_https" {
  security_group_id = aws_security_group.ecs.id
  type              = "egress"
  description       = "HTTPS for AWS API calls (ECR, DynamoDB, CloudWatch, Secrets Manager)"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
}
