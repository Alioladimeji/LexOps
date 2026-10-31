# LexiOps — Claude Code Project Instructions

## Project overview

LexiOps is a demonstration Enterprise Operations Management API built with FastAPI, deployed to Amazon ECS Fargate. This CLAUDE.md tells you how to work in this repository.

## Architecture summary

```
Internet → ALB (public subnets) → ECS Fargate tasks (private subnets) → DynamoDB
```

- **VPC**: `10.40.0.0/16` across two Availability Zones
- **Application**: FastAPI on port 8000 in Docker
- **Registry**: Amazon ECR (created by `terraform/bootstrap/ecr/`)
- **State**: S3 bucket (created by `terraform/bootstrap/state/`)
- **Compute**: AWS Fargate — tasks scale from 2 to 6 based on CPU
- **CI/CD**: GitHub Actions with OIDC (no long-lived credentials)

## Repository structure

```
application/         FastAPI source, Dockerfile, tests
terraform/           Main infrastructure (all resources here)
terraform/bootstrap/ Pre-requisite resources (ECR, state bucket)
.github/workflows/   CI (ci.yml) and deploy (deploy.yml)
.claude/             These instructions and custom skills
scripts/guardrails/  PreToolUse hook
docs/                Architecture and interview notes
```

## Expected agent workflow

1. **Read before writing.** Inspect the relevant files before making changes.
2. **Explain significant changes.** For any Terraform resource change, state what will be created, modified, or destroyed.
3. **Make small changes and verify.** After editing Terraform, run `terraform fmt -recursive` and `terraform validate` (with `-backend=false`). After editing Python, run the test suite.
4. **Never invent results.** Do not claim tests pass, images were pushed, or infrastructure was deployed unless actual command output confirms it.
5. **Ask when uncertain.** If a change could affect production or delete resources, ask before proceeding.

## Terraform standards

- Group resources by concern, not by resource type. All ECS resources stay in `ecs.tf`.
- Use `jsonencode()` for ECS container definitions, not raw JSON strings.
- Use `aws_security_group_rule` (not inline rules) when security groups cross-reference each other.
- Use `count` for optional resources (HTTPS listener, Secrets Manager policy).
- Set `lifecycle { ignore_changes = [desired_count] }` on `aws_ecs_service` — autoscaling manages this.
- Never commit `*.tfvars` files — they are gitignored. Use `terraform.tfvars.example` as the template.
- Use descriptive resource names: `${var.project}-${var.environment}-<purpose>`.
- Add a comment on any architectural decision that is not immediately obvious.

## Coding conventions

- Python: follow the style in `application/main.py`. Use type hints. Use Pydantic models for request/response validation.
- Log the exception TYPE, never the message or stack trace, to avoid leaking internals.
- Never log or return internal exception details to HTTP clients.
- Environment variables only for AWS configuration — no hardcoded region or table names.
- All tests use `unittest.mock.patch("main.get_table", ...)` — never talk to real AWS.

## Security requirements

- No plaintext secrets in source code, Terraform files, or container definitions.
- API keys go through Secrets Manager → ECS `secrets` block → container env var.
- ECS tasks must stay in private subnets with `assign_public_ip = false`.
- IAM policies must be least-privilege — no wildcards in actions or resources.
- The task role grants only the three DynamoDB actions the app uses.
- The execution role grants ECR and CloudWatch access via the AWS-managed policy.

## Testing requirements

- Run all tests before claiming a code change is correct:
  ```
  PYTHONPATH=application pytest -q application/tests
  ```
- Every new endpoint should have a corresponding test case.
- Mocks must cover both the success path and the error/not-found path.

## Prohibited operations

The following must NEVER be run without explicit human approval:

- `terraform apply` — all infrastructure changes go through the CI/CD pipeline
- `terraform destroy` — destructive, requires human decision
- `terraform import` / `terraform state` — state mutations require review
- `aws iam create-*` / `aws iam delete-*` — IAM changes need review
- `aws secretsmanager get-secret-value` — secrets must not be retrieved by the agent
- `git push --force` — history rewriting is not permitted
- `rm -rf` on any path containing infrastructure or application code

These are also enforced by the PreToolUse hook in `scripts/guardrails/pre_tool_use.py`.

## Custom skills

Invoke these with `/terraform-review`, `/container-review`, and `/security-review`.

- **terraform-review**: Checks structure, networking, IAM, HA, security, cost, formatting and validation.
- **container-review**: Checks Dockerfile, non-root user, image size, secrets, health checks, ECS compatibility.
- **security-review**: Checks IAM, secrets, security groups, network isolation, OIDC trust, CI/CD permissions.

## Guardrail limitations

The PreToolUse hook (`scripts/guardrails/pre_tool_use.py`) is a soft guardrail only. It can be bypassed by creative command construction. Real security comes from:
- IAM least-privilege roles (the agent's AWS credentials must not be administrator)
- Operating-system isolation
- Human approval for any `terraform apply` or infrastructure change

Never tell users this hook provides complete security.
