# LexiOps Architecture

## Overview

LexiOps is a serverless container deployment: a FastAPI application running on
AWS Fargate behind an Application Load Balancer, with DynamoDB as the data store.

```
Internet
   │
   ▼
Application Load Balancer (public subnets, 2 AZs)
   │  port 80 (→443 redirect if HTTPS configured)
   ▼
ECS Fargate service (private subnets, 2 AZs, 2–6 tasks)
   │  port 8000
   ▼
FastAPI container (awsvpc networking)
   │
   ├──► DynamoDB (operations table)
   ├──► CloudWatch Logs (awslogs driver)
   └──► Secrets Manager (API key, optional)
```

## Networking

- **VPC**: `10.40.0.0/16`, DNS support and hostnames enabled.
- **Public subnets** (`10.40.1.0/24`, `10.40.2.0/24`): ALB and NAT Gateways.
- **Private subnets** (`10.40.10.0/24`, `10.40.11.0/24`): ECS Fargate tasks.
- **Internet Gateway**: one, attached to the VPC; public route table default route.
- **NAT Gateways**: one per AZ, each with its own EIP. Each private subnet routes
  to its own NAT Gateway, keeping outbound traffic in-AZ and resilient to AZ failure.

## Security groups

Two security groups with cross-references implemented via separate
`aws_security_group_rule` resources to avoid a circular dependency:

- **ALB SG**: inbound 80/443 from `0.0.0.0/0`; outbound 8000 to the ECS SG only.
- **ECS SG**: inbound 8000 from the ALB SG only; outbound 443 to `0.0.0.0/0`.

The container port is never exposed directly to the internet.

## Compute

- **ECS cluster** with Container Insights enabled.
- **Task definition**: Fargate, `awsvpc`, 256 CPU / 512 MiB, port 8000.
- **Service**: desired count 2, deployed across both private subnets,
  `assign_public_ip = false`, deployment circuit breaker with rollback.
- **Autoscaling**: Application Auto Scaling target tracking on
  `ECSServiceAverageCPUUtilization` at 60%, min 2 / max 6 tasks,
  scale-out cooldown 60s, scale-in cooldown 120s.

## IAM

- **Execution role**: AWS-managed `AmazonECSTaskExecutionRolePolicy` (ECR pull,
  CloudWatch write) plus scoped `secretsmanager:GetSecretValue` on the API secret ARN.
- **Task role**: `dynamodb:DescribeTable`, `GetItem`, `PutItem` on the operations
  table ARN only. No wildcards.

## Data

- **DynamoDB**: `lexiops-operations-<env>`, partition key `operation_id` (String),
  `PAY_PER_REQUEST`, SSE encryption, PITR enabled, deletion protection in prod.

## Observability

- **CloudWatch log group**: `/ecs/lexiops-<env>`, configurable retention.
- **Alarms**: ECS CPU > 80% for 2 minutes; ALB unhealthy target count > 0.
- **Container Insights**: enhanced metrics for the ECS cluster.

## CI/CD

- **CI** (`ci.yml`): tests, Docker build, Terraform fmt + validate.
- **Deploy** (`deploy.yml`): manual trigger, GitHub OIDC → AWS, ECR push by
  commit SHA, render new task definition revision, deploy to ECS, wait for stability.

## State management

- **State bucket** (`terraform/bootstrap/state/`): S3, versioned, encrypted,
  public access blocked, `BucketOwnerEnforced` ACLs, `prevent_destroy`.
- **ECR** (`terraform/bootstrap/ecr/`): immutable tags, scan on push, AES256,
  lifecycle policy (drop untagged after 1 day, keep 10 most recent tagged).

## Bootstrap sequence

1. `terraform/bootstrap/state` → create S3 state bucket.
2. Copy the bucket name into `terraform/main.tf` backend block.
3. `terraform/bootstrap/ecr` → create ECR repository.
4. Build and push the first image to ECR.
5. `terraform/` → provision VPC, ALB, ECS, DynamoDB, IAM, monitoring.
6. Configure GitHub Actions variables and the OIDC trust role.
