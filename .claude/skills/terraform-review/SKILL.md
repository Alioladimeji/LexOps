# Terraform Review Skill

When invoked, perform a structured review of the LexiOps Terraform configuration.
Work through each section below and report findings with file references.

## 1. File structure

- Are all resources grouped correctly?
  - `network.tf`: VPC, subnets, IGW, NAT, route tables
  - `security.tf`: security groups and rules
  - `alb.tf`: ALB, target group, listeners
  - `iam.tf`: execution role and task role
  - `data.tf`: data sources, DynamoDB
  - `ecs.tf`: cluster, task definition, service, autoscaling
  - `monitoring.tf`: log group, alarms
- Are there any misplaced resources?
- Do bootstrap configs (state/, ecr/) stand alone with their own provider blocks?

## 2. Provider and backend

- Does `main.tf` declare `required_version` and `required_providers` with pinned versions?
- Does the backend block have a placeholder bucket name (not a real value committed)?
- Does `provider.tf` apply `default_tags`?

## 3. Variable hygiene

- Does every variable have a `description`?
- Are sensitive values (`certificate_arn`, `api_secret_arn`) defaulted to empty string rather than required?
- Is `container_image` intentionally without a default (so a real tag is always supplied)?
- Are there validation blocks where useful?

## 4. Networking

- CIDR: VPC is `10.40.0.0/16`, public subnets in the first range, private subnets in the second.
- Are there exactly two public and two private subnets across two AZs?
- Does the Internet Gateway attach to the VPC?
- Is there one NAT Gateway per AZ (for HA)?
- Does each private subnet have its own route table pointing to its own NAT Gateway?
- Are EIPs allocated in the `vpc` domain?

## 5. Security groups

- Is the ECS container port (8000) NOT open to `0.0.0.0/0`?
- Does ALB egress restrict outbound to port 8000 to the ECS security group?
- Does ECS inbound allow port 8000 only from the ALB security group?
- Is the circular dependency handled (separate `aws_security_group_rule` resources)?
- Does ECS outbound allow HTTPS (443) for AWS API calls?

## 6. ALB

- Is `target_type = "ip"` set on the target group? (Required for Fargate awsvpc.)
- Does the health check target `/health`?
- Does `matcher = "200"` not accept non-2xx responses?
- Are HTTP and HTTPS listener conditional logic correct?
- If no certificate is configured, is the HTTP-only warning documented?

## 7. IAM — least privilege check

- Execution role: uses the AWS-managed ECS task execution policy only?
- Execution role: Secrets Manager permission scoped to `var.api_secret_arn` specifically?
- Task role: DynamoDB `GetItem`, `PutItem`, `DescribeTable` only?
- Task role: Resource restricted to `aws_dynamodb_table.operations.arn` (not `*`)?
- No wildcard actions (`dynamodb:*`, `*`) anywhere?
- Are both roles using `ecs-tasks.amazonaws.com` as the trust principal?

## 8. ECS

- `network_mode = "awsvpc"`, `requires_compatibilities = ["FARGATE"]`?
- Is `assign_public_ip = false` set in network_configuration?
- Are tasks placed in private subnets?
- Is the deployment circuit breaker enabled with rollback?
- Is `lifecycle { ignore_changes = [desired_count] }` set (to preserve autoscaling)?
- Does the task definition use `jsonencode()` for container definitions?
- Is `awslogs` the log driver with the correct log group reference?
- Does the container health check start with a sufficient `startPeriod` (e.g., 60s)?

## 9. Autoscaling

- Is this `aws_appautoscaling_target` (ECS task autoscaling), NOT `aws_autoscaling_group`?
- Is `resource_id` in the format `service/{cluster}/{service}`?
- Is `scalable_dimension = "ecs:service:DesiredCount"`?
- Is `service_namespace = "ecs"`?
- Does the CPU target tracking policy target 60% utilisation?
- Are scale-out (60s) and scale-in (120s) cooldowns set?

## 10. DynamoDB

- `billing_mode = "PAY_PER_REQUEST"`?
- `hash_key = "operation_id"` as type `S`?
- Server-side encryption enabled?
- Point-in-time recovery enabled?
- Deletion protection conditional on `var.environment == "prod"`?

## 11. High availability

- ALB deployed across both public subnets?
- ECS service deployed across both private subnets?
- `desired_count >= 2`?
- `min_capacity >= 2` on the autoscaling target?
- Two NAT Gateways (one per AZ)?

## 12. Cost flags

- Two NAT Gateways: ~$64/month. Is this documented as a dev vs prod trade-off?
- Container Insights enabled: additional CloudWatch charges noted?
- DynamoDB PAY_PER_REQUEST: appropriate for demo (no idle capacity cost)?

## 13. Formatting and validation

Run:
```
cd terraform
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

Report any formatting violations, init errors, or validation errors.
