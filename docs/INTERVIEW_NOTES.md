# LexiOps Interview Notes

Anticipated technical interview questions with answers drawn directly from this implementation.

---

## 1. Walk me through the architecture.

Internet traffic hits an internet-facing Application Load Balancer deployed across
two public subnets in two Availability Zones. The ALB forwards requests on port 8000
to an ECS Fargate service whose tasks run in private subnets — no public IP address.
Tasks connect to DynamoDB over HTTPS, write logs to CloudWatch, and can pull secrets
from Secrets Manager. All infrastructure is provisioned with Terraform. Docker images
are stored in ECR and deployed via GitHub Actions using OIDC authentication.

---

## 2. Why Fargate instead of EKS?

Fargate removes the need to manage EC2 instances, node pools, or Kubernetes control
planes. For a stateless HTTP service at this scale, ECS plus Fargate is significantly
simpler to operate and to explain. EKS provides more power (multi-container pods,
Helm, custom schedulers) but also more operational overhead. The brief was to
demonstrate practical cloud and DevOps skills; Fargate lets me focus on networking,
IAM, observability, and CI/CD without the Kubernetes learning curve distraction.

---

## 3. What is the difference between the ECS execution role and the task role?

The **execution role** is used by the ECS agent (the infrastructure layer). It
allows ECS to pull the container image from ECR, write log streams to CloudWatch,
and retrieve the API key from Secrets Manager before the container starts. The
container never uses this role directly.

The **task role** is assumed by the running container itself. It provides only the
DynamoDB permissions the application needs: `DescribeTable`, `GetItem`, `PutItem`,
scoped to the specific table ARN. If the container were compromised, the task role
limits what it can do in AWS.

---

## 4. How does ECS autoscaling work here, and how is it different from EC2 Auto Scaling?

An `aws_appautoscaling_target` registers the ECS service as a scalable dimension
(`ecs:service:DesiredCount`). A target tracking policy watches the
`ECSServiceAverageCPUUtilization` metric. When the service average CPU exceeds 60%,
Application Auto Scaling increases the desired task count (up to 6). When CPU falls,
it decreases the count (down to 2) after a 120-second cooldown.

This is fundamentally different from EC2 Auto Scaling Groups. EC2 ASGs manage the
fleet of virtual machines. Here there are no EC2 instances — Fargate provisions
compute automatically. We are scaling logical task replicas, not physical machines.
The `lifecycle { ignore_changes = [desired_count] }` block in the service resource
prevents Terraform from resetting the count after autoscaling acts.

---

## 5. How does GitHub OIDC authentication work?

GitHub Actions mints a short-lived OIDC token when a job runs. The job exchanges
that token for temporary AWS credentials by calling `sts:AssumeRoleWithWebIdentity`
against an IAM role. The role's trust policy specifies the GitHub OIDC provider
endpoint and a `sub` condition that restricts trust to the exact repository and
branch. No static `AWS_ACCESS_KEY_ID` or `AWS_SECRET_ACCESS_KEY` is stored in
GitHub secrets, eliminating the risk of long-lived credential leaks. Temporary
credentials expire after the session (default 1 hour).

---

## 6. Why are there two NAT Gateways?

One NAT Gateway per Availability Zone ensures that if an AZ becomes unavailable,
private tasks in the healthy AZ still have outbound internet access (for ECR image
pulls, DynamoDB API calls, CloudWatch writes). With a single NAT Gateway, a failure
of the NAT Gateway's AZ would remove outbound access from all private subnets.

The trade-off is cost: each NAT Gateway costs approximately $32/month plus data
processing charges. For a development environment, a single NAT Gateway is
documented as the lower-cost option, with the AZ dependency clearly noted.

---

## 7. How do you handle secrets?

Secrets are never placed in Terraform files, container definitions, environment
variables, or source code. The API key is stored in AWS Secrets Manager. When
`api_secret_arn` is set, the ECS task definition includes a `secrets` block
that tells ECS to inject the secret value as the `API_KEY` environment variable
at task launch time. The execution role has a scoped `secretsmanager:GetSecretValue`
permission on that specific secret ARN only. The container sees a plain env var;
the ARN never appears in application logs.

---

## 8. Explain the deployment circuit breaker.

The `deployment_circuit_breaker { enable = true; rollback = true }` block tells
ECS to monitor a new deployment. If tasks fail to start, crash, or never pass
their health checks within the deployment window, ECS automatically rolls back to
the previous healthy task definition revision. Without this, a bad deployment could
leave the service stuck in a degraded state until someone manually intervened.
Rollback is faster than a manual re-deploy and reduces the blast radius of a bad
image push.

---

## 9. What does the PreToolUse guardrail do and why is it not enough on its own?

The hook (`scripts/guardrails/pre_tool_use.py`) intercepts Bash commands before
Claude Code runs them. It pattern-matches against a list of prohibited operations
(terraform apply, terraform destroy, IAM mutations, secret retrieval, force-push,
recursive deletes) and blocks any that match. It fails closed — if it cannot parse
the input, it blocks the command.

It is not a security boundary because it can be bypassed by creative command
construction (base64 encoding, shell aliases, subshells). Real enforcement comes
from three layers: least-privilege IAM roles for the agent's AWS credentials
(it should not have AdministratorAccess), operating-system isolation, and human
approval before any `terraform apply` runs. The hook is a convenience guardrail
to catch accidental or naive dangerous commands, not a production security control.

---

## 10. How would you troubleshoot a failing ECS task?

1. Check the CloudWatch log group `/ecs/lexiops-dev` for the task's log stream.
2. Use `aws ecs describe-tasks` to see the stopped reason and exit code.
3. Check the ALB target group health in the EC2 console — if the `/health`
   endpoint is not returning 200, the task is failing health checks.
4. Check the CloudWatch alarm for unhealthy ALB targets — it fires if any target
   fails health checks.
5. If it is a startup failure, increase `startPeriod` in the container health
   check. If it is a DynamoDB connectivity issue, check the ECS security group
   egress rule (port 443 to `0.0.0.0/0`) and the task role DynamoDB permission.
6. Run `aws ecs describe-services` to check the deployment event log for the
   circuit breaker status and rollback events.
