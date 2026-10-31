# LexiOps

**Enterprise Operations Management API — AWS ECS Fargate · Terraform · GitHub Actions CI/CD**

A demonstration project built for a junior Cloud/DevOps Engineering interview. LexiOps is a containerised FastAPI service deployed to Amazon ECS Fargate with full infrastructure-as-code in Terraform, a GitHub Actions deployment pipeline using OIDC authentication, and Claude Code guardrails that demonstrate responsible agentic AI-assisted engineering.

---

## Business problem and solution

Enterprise branches need a central system to create and retrieve operational records. LexiOps provides a REST API backed by DynamoDB that any branch can call over HTTPS. The deployment is highly available (two Availability Zones), auto-scaling (2–6 tasks based on CPU), and observable (CloudWatch logs and alarms).

---

## Project objectives

- Practical AWS networking: VPC, subnets, IGW, NAT Gateways, route tables
- Infrastructure as Code with Terraform, including remote state management
- Docker containerisation and Amazon ECR image lifecycle management
- Amazon ECS with AWS Fargate — serverless container execution
- Application Load Balancing with health checks and optional HTTPS
- High availability across multiple Availability Zones
- ECS service autoscaling (Application Auto Scaling, not EC2 ASGs)
- IAM with least-privilege separation of execution and task roles
- DynamoDB with encryption, point-in-time recovery and PAY_PER_REQUEST billing
- CloudWatch monitoring, alarms, and Container Insights
- GitHub Actions CI/CD with OIDC authentication (no stored AWS credentials)
- Agentic AI engineering with safety guardrails and custom review skills

---

## Technology stack

| Layer | Technology |
|---|---|
| API | FastAPI 0.115, Python 3.12, Uvicorn |
| Container | Docker (python:3.12-slim), Amazon ECR |
| Compute | Amazon ECS + AWS Fargate |
| Load balancing | Application Load Balancer |
| Database | Amazon DynamoDB |
| IAC | Terraform ~> 5.0 (AWS provider) |
| CI/CD | GitHub Actions + AWS OIDC |
| Monitoring | Amazon CloudWatch (Logs, Metrics, Alarms, Container Insights) |
| Secrets | AWS Secrets Manager (optional) |

---

## Architecture overview

```mermaid
flowchart TD
    subgraph internet["Internet"]
        Users["Users / Clients"]
    end

    subgraph aws["AWS — us-west-1"]
        subgraph vpc["VPC 10.40.0.0/16"]
            subgraph az1["Availability Zone A"]
                pubA["Public Subnet\n10.40.1.0/24"]
                privA["Private Subnet\n10.40.10.0/24"]
                natA["NAT Gateway A"]
            end
            subgraph az2["Availability Zone B"]
                pubB["Public Subnet\n10.40.2.0/24"]
                privB["Private Subnet\n10.40.11.0/24"]
                natB["NAT Gateway B"]
            end

            IGW["Internet Gateway"]
            ALB["Application Load Balancer\nport 80 / 443"]

            taskA["ECS Task\nFastAPI :8000"]
            taskB["ECS Task\nFastAPI :8000"]
        end

        ECR["Amazon ECR\nContainer Registry"]
        DDB["Amazon DynamoDB\noperations table"]
        CW["CloudWatch\nLogs + Alarms"]
        SM["Secrets Manager\nAPI Key (optional)"]
    end

    subgraph cicd["GitHub Actions"]
        CI["CI Workflow\ntests · build · validate"]
        Deploy["Deploy Workflow\nOIDC → ECR push → ECS deploy"]
    end

    Users -->|HTTP/HTTPS| ALB
    ALB --> taskA
    ALB --> taskB
    pubA --> natA --> privA
    pubB --> natB --> privB
    taskA --> DDB
    taskB --> DDB
    taskA --> CW
    taskB --> CW
    taskA -.->|secret injection| SM
    Deploy -->|push image| ECR
    Deploy -->|update task def| taskA
    Deploy -->|update task def| taskB
    ECR -.->|image pull| taskA
    ECR -.->|image pull| taskB
```

---

## Repository structure

```
lexiops/
├── application/
│   ├── main.py                  FastAPI application
│   ├── requirements.txt         Pinned production dependencies
│   ├── requirements-dev.txt     Test dependencies
│   ├── Dockerfile               Multi-stage image, non-root user
│   └── tests/
│       └── test_health.py       Unit tests (no real AWS)
│
├── terraform/
│   ├── main.tf                  Terraform settings + S3 backend
│   ├── provider.tf              AWS provider + default tags
│   ├── variables.tf             All input variables
│   ├── terraform.tfvars.example Copy to terraform.tfvars
│   ├── outputs.tf               Exported values after apply
│   ├── network.tf               VPC, subnets, IGW, NAT, routes
│   ├── security.tf              ALB and ECS security groups
│   ├── alb.tf                   ALB, target group, listeners
│   ├── iam.tf                   Execution role + task role
│   ├── data.tf                  DynamoDB table, data sources
│   ├── ecs.tf                   Cluster, task def, service, autoscaling
│   ├── monitoring.tf            CloudWatch log group + alarms
│   └── bootstrap/
│       ├── ecr/                 ECR repository (create first)
│       └── state/               S3 state bucket (create first)
│
├── .github/workflows/
│   ├── ci.yml                   Tests, Docker build, Terraform validate
│   └── deploy.yml               OIDC → ECR → ECS deploy (manual trigger)
│
├── .claude/
│   ├── settings.json            Claude Code permissions + PreToolUse hook
│   └── skills/
│       ├── terraform-review/    /terraform-review skill
│       ├── container-review/    /container-review skill
│       └── security-review/     /security-review skill
│
├── scripts/guardrails/
│   └── pre_tool_use.py          PreToolUse guardrail hook
│
├── docs/
│   ├── architecture.md          Technical architecture reference
│   └── INTERVIEW_NOTES.md       Interview Q&A based on this code
│
├── CLAUDE.md                    Claude Code project instructions
├── .gitignore                   Excludes tfvars, tfstate, .env, venv
├── .dockerignore                Limits Docker build context
└── README.md                    This file
```

---

## Application functionality

The FastAPI application exposes four endpoints:

| Method | Path | Description |
|---|---|---|
| GET | `/health` | Liveness check — confirms the process is running |
| GET | `/ready` | Readiness check — verifies DynamoDB connectivity |
| POST | `/operations` | Create a new operational record |
| GET | `/operations/{id}` | Retrieve an operational record by ID |

### Request payload (POST /operations)

```json
{
  "branch_id": "branch-london-01",
  "operation_type": "AUDIT",
  "description": "Annual compliance audit",
  "metadata": { "priority": "high" }
}
```

### Response

```json
{
  "operation_id": "a3b4c5d6-...",
  "branch_id": "branch-london-01",
  "operation_type": "AUDIT",
  "description": "Annual compliance audit",
  "metadata": { "priority": "high" },
  "created_at": "2026-10-30T10:00:00+00:00"
}
```

### Environment variables

| Variable | Purpose | Default |
|---|---|---|
| `AWS_REGION` | Region for DynamoDB | `us-west-1` |
| `DYNAMODB_TABLE` | DynamoDB table name | `lexiops-operations-dev` |
| `API_KEY` | API key injected by Secrets Manager | unset |

---

## AWS infrastructure explanation

### VPC and subnet architecture

A custom VPC (`10.40.0.0/16`) is created with DNS support and DNS hostnames enabled. This gives containers resolvable hostnames and allows them to reach AWS service endpoints by name.

**Public subnets** (`10.40.1.0/24`, `10.40.2.0/24`) — one per AZ — host the Application Load Balancer and NAT Gateways. Resources in public subnets can receive inbound connections from the internet.

**Private subnets** (`10.40.10.0/24`, `10.40.11.0/24`) — one per AZ — host ECS Fargate tasks. These subnets have no inbound route from the internet. Tasks reach AWS APIs outbound through the NAT Gateways.

### High availability design

Every component is deployed across two Availability Zones:

- The ALB is attached to both public subnets — if one AZ fails, the ALB continues serving from the other.
- The ECS service specifies both private subnets — ECS distributes tasks across AZs automatically.
- Two NAT Gateways (one per AZ) ensure outbound connectivity remains available per-AZ.

The minimum task count is 2 (one per AZ). Even under minimum load, the service tolerates a full AZ failure.

**Cost note — two NAT Gateways vs one:** Each NAT Gateway costs approximately $32/month plus data processing charges. Two NAT Gateways cost ~$64/month but maintain AZ isolation. For development, one NAT Gateway reduces cost to ~$32/month; the private route tables for both AZs would then point to `aws_nat_gateway.main[0]`. The AZ dependency is documented in `network.tf`.

### ALB traffic flow

```
Client
  │ TCP 80 or 443
  ▼
ALB (internet-facing, both public subnets)
  │ health check: GET /health → 200
  │ forward: HTTP port 8000 to target group
  ▼
ECS tasks (ip-type targets, private subnets)
  │ port 8000, FastAPI
  ▼
Response returned through ALB to client
```

When `certificate_arn` is set, the HTTP listener redirects to HTTPS (301) and an HTTPS listener is created on port 443. Without a certificate, the HTTP listener forwards directly — appropriate for a controlled demo, not for production.

### Docker containerisation

The Dockerfile uses `python:3.12-slim` as the base image (small footprint, no unnecessary tools). Dependencies are installed before application code is copied so the pip install layer is cached and not re-run on every code change. A non-root system user (`appuser`) is created and used to run Uvicorn, following the principle of least privilege at the OS level.

The build context is the `application/` directory:
```bash
docker build -t lexiops-api:local -f application/Dockerfile application/
```

### ECR image management

The ECR repository (`terraform/bootstrap/ecr/`) is configured with:
- **Immutable image tags** — a pushed tag cannot be overwritten, ensuring every deployment uses exactly the intended image.
- **Scan on push** — AWS Inspector scans each image for CVEs on push.
- **Lifecycle policy** — untagged images are removed after 1 day; only the 10 most recent tagged images are retained. This controls storage cost.

The CI/CD pipeline tags images with the Git commit SHA, making every pushed image traceable to a specific commit.

### ECS Fargate deployment

The ECS task definition specifies:
- `network_mode = "awsvpc"` — each task gets its own network interface and private IP
- `requires_compatibilities = ["FARGATE"]` — AWS provisions the underlying compute
- `cpu = 256, memory = 512` — 0.25 vCPU, 512 MiB
- The container receives environment variables for `AWS_REGION` and `DYNAMODB_TABLE`

The ECS service maintains a desired task count, attaches tasks to the target group (target type `ip`, required for Fargate awsvpc mode), and uses a deployment circuit breaker with rollback.

**Why `target_type = "ip"` not `instance`:** Fargate tasks use `awsvpc` networking. Each task has its own ENI and IP. The ALB registers task IPs directly. There are no EC2 instances to register as targets.

### ECS autoscaling explanation

Application Auto Scaling adjusts the ECS service's `DesiredCount` based on CPU utilisation. This is task-level scaling, not instance scaling — Fargate provisions the compute automatically.

- **Target**: keep average CPU at 60%
- **Scale out**: when CPU exceeds 60%, add tasks (up to 6), wait 60s before adding more
- **Scale in**: when CPU falls, remove tasks (down to 2), wait 120s to prevent flapping

The `lifecycle { ignore_changes = [desired_count] }` block in the ECS service resource prevents Terraform from resetting the task count to `var.desired_count` after autoscaling has changed it.

**Key distinction:** `aws_appautoscaling_target` with `service_namespace = "ecs"` scales ECS tasks. `aws_autoscaling_group` scales EC2 instances. These are completely different resources for completely different scaling problems.

### DynamoDB integration

The operations table uses `PAY_PER_REQUEST` billing — ideal for a demo with unpredictable or low traffic, as there is no idle capacity cost. The partition key is `operation_id` (a UUID generated by the application). There are no sort keys — each operation is retrieved by its unique ID.

Point-in-time recovery allows restoring the table to any second in the last 35 days. Deletion protection is enabled automatically when `var.environment = "prod"`.

### IAM execution role versus task role

Two IAM roles serve distinct purposes:

**Execution role** (`lexiops-dev-ecs-execution-role`) — used by ECS infrastructure:
- Pull container images from ECR
- Write log streams to CloudWatch
- Retrieve the API key from Secrets Manager at task launch

**Task role** (`lexiops-dev-ecs-task-role`) — assumed by the running container:
- `dynamodb:DescribeTable` — used by the `/ready` health check
- `dynamodb:GetItem` — GET /operations/{id}
- `dynamodb:PutItem` — POST /operations

Both roles restrict their trust principal to `ecs-tasks.amazonaws.com`. The task role resource ARN is the specific DynamoDB table ARN — not `*`.

### CloudWatch observability

- **Log group** `/ecs/lexiops-dev`: all container stdout/stderr. Retention configurable (default 30 days).
- **CPU alarm**: fires if ECS average CPU exceeds 80% for 2 consecutive minutes.
- **Unhealthy target alarm**: fires if any ALB target fails its health check.
- **Container Insights**: enabled on the ECS cluster for enhanced CPU, memory, network and storage metrics.

To investigate an issue:
```bash
# Tail recent logs
aws logs tail /ecs/lexiops-dev --follow

# Describe stopped tasks
aws ecs describe-tasks --cluster lexiops-dev --tasks <task-arn>

# Check ALB target health
aws elbv2 describe-target-health --target-group-arn <arn>
```

---

## Terraform architecture

### File organisation

| File | Contents |
|---|---|
| `main.tf` | Terraform settings block, S3 backend configuration |
| `provider.tf` | AWS provider, region, default tags |
| `variables.tf` | All input variables with descriptions and defaults |
| `outputs.tf` | Values exported after apply |
| `network.tf` | VPC, subnets, IGW, NAT Gateways, route tables |
| `security.tf` | Security groups and `aws_security_group_rule` resources |
| `alb.tf` | ALB, target group, HTTP/HTTPS listeners |
| `iam.tf` | Execution role, task role, policies |
| `data.tf` | DynamoDB table, `aws_caller_identity`, `aws_region` |
| `ecs.tf` | Cluster, task definition, service, autoscaling |
| `monitoring.tf` | CloudWatch log group, CPU alarm, unhealthy target alarm |

### Terraform state management

State is stored in an S3 bucket created by `terraform/bootstrap/state/`. The bucket has versioning, SSE encryption, public access blocking, and `prevent_destroy`.

For Terraform >= 1.10, S3 native locking (`use_lockfile = true`) prevents concurrent applies. For earlier versions, add a DynamoDB lock table and use `dynamodb_table` in the backend block.

**Bootstrap sequence** (do this once):
```bash
# 1. Create the state bucket
cd terraform/bootstrap/state
terraform init
terraform apply

# 2. Copy the output bucket name into terraform/main.tf backend block
terraform output state_bucket_name

# 3. Create the ECR repository
cd ../ecr
terraform init
terraform apply

# 4. Push your first image (see "Pushing the Docker image" below)
# 5. Initialise and apply the main stack
cd ../../
terraform init   # uses the S3 backend
terraform apply
```

---

## GitHub Actions CI/CD

### CI workflow (`ci.yml`)

Triggered on every push to `main` and on pull requests. Three jobs run in parallel after the test job:

1. **test**: Install dependencies, run `pytest` (no AWS credentials needed)
2. **docker-build**: Build the Docker image to verify the Dockerfile is correct
3. **terraform**: `fmt -check`, `init -backend=false`, `validate` for the main stack and both bootstrap configs

### Deployment workflow (`deploy.yml`)

Triggered manually (`workflow_dispatch`) with an environment selection. This deliberate separation means infrastructure changes (terraform apply) and application deployments are independent processes under human control.

Steps:
1. Checkout repository
2. Exchange GitHub OIDC token for temporary AWS credentials
3. Authenticate with ECR
4. Build and push Docker image tagged with `${{ github.sha }}`
5. Download current ECS task definition
6. Render a new revision with the updated image URI
7. Deploy the new revision to ECS and wait for stability
8. Verify the running service state

### GitHub OIDC authentication

GitHub Actions mints a short-lived OIDC token per job. The `aws-actions/configure-aws-credentials` action exchanges this token for temporary STS credentials via `AssumeRoleWithWebIdentity`. No static access keys are stored in GitHub secrets.

The IAM role trust policy must include:

```json
{
  "Effect": "Allow",
  "Principal": { "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com" },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
      "token.actions.githubusercontent.com:sub": "repo:YOUR_ORG/lexiops:ref:refs/heads/main"
    }
  }
}
```

The `sub` condition restricts the trusted identity to a specific repository and branch. Wildcards (`repo:*`) must not be used.

The deploy role needs these permissions:
- `ecr:GetAuthorizationToken`
- `ecr:BatchCheckLayerAvailability`, `ecr:PutImage`, `ecr:InitiateLayerUpload`, `ecr:UploadLayerPart`, `ecr:CompleteLayerUpload`
- `ecs:DescribeTaskDefinition`, `ecs:RegisterTaskDefinition`
- `ecs:DescribeServices`, `ecs:UpdateService`
- `iam:PassRole` on the ECS execution and task roles

### Required GitHub Actions variables

Set these under **Settings → Secrets and variables → Actions → Variables**:

| Variable | Example value |
|---|---|
| `AWS_REGION` | `us-west-1` |
| `AWS_DEPLOY_ROLE_ARN` | `arn:aws:iam::123456789012:role/lexiops-github-deploy` |
| `ECR_REPOSITORY` | `lexiops` |
| `ECS_CLUSTER` | `lexiops-dev` |
| `ECS_SERVICE` | `lexiops-dev` |
| `ECS_TASK_FAMILY` | `lexiops-dev` |
| `ECS_CONTAINER_NAME` | `lexiops-app` |

---

## Claude Code agentic engineering

### Overview

This project demonstrates how an AI agent (Claude Code) can accelerate infrastructure development while operating within explicit safety constraints. The guardrails use three layers:

1. **CLAUDE.md** — project instructions defining what the agent should and should not do
2. **Custom skills** — `/terraform-review`, `/container-review`, `/security-review`
3. **PreToolUse hook** — Python script that intercepts and blocks dangerous Bash commands

### AI permissions and guardrails

`.claude/settings.json` defines allow and deny lists for tools:

- **Allowed**: read operations, `terraform fmt/init/validate/plan`, `pytest`, `docker build`, `git status/log/diff`
- **Denied**: `terraform apply/destroy/import/state`, destructive IAM operations, secret retrieval, force-push, recursive deletes

`scripts/guardrails/pre_tool_use.py` runs on every Bash command and blocks prohibited patterns. It fails closed — if it cannot parse its input, it blocks the command.

**Limitations (important):** The hook is heuristic and can be bypassed by creative command construction. It is a soft guardrail, not a security boundary. Real security comes from:
- Least-privilege IAM credentials for the agent (not AdministratorAccess)
- Human approval before any `terraform apply`
- OS-level isolation

Never give an AI agent unrestricted AWS administrator credentials.

---

## Security considerations

- ECS tasks run in private subnets with `assign_public_ip = false`
- Container port 8000 is not exposed to the internet — ALB mediates all access
- Security groups use explicit allow rules; no default wide-open rules
- IAM task role grants only three DynamoDB actions on the specific table ARN
- No wildcard actions or resources in any IAM policy
- Secrets are injected at runtime via Secrets Manager, not stored in code
- ECR images use immutable tags — a deployed tag cannot be silently overwritten
- Terraform state is encrypted, versioned, and has public access blocked
- GitHub OIDC replaces long-lived credentials; the trust condition is repository-scoped
- The Dockerfile runs as a non-root user

**This project uses production-oriented controls but is not production-ready.** A real production deployment would require: a custom domain with ACM certificate, HTTPS enforced, WAF on the ALB, VPC Flow Logs, AWS Config rules, centralised logging, proper secret rotation, and a hardened CI/CD pipeline with commit-SHA-pinned Actions.

---

## Cost considerations

Running the full stack in `us-west-1` with default settings:

| Resource | Approximate cost |
|---|---|
| 2× NAT Gateways | ~$64/month + data processing |
| ALB | ~$18/month + LCU charges |
| 2× Fargate tasks (256 CPU / 512 MiB) | ~$15/month |
| DynamoDB PAY_PER_REQUEST | $0 idle, $1.25 per million writes |
| CloudWatch Container Insights | ~$0.50 per task per month |
| ECR storage | ~$0.10/GB/month |
| **Total (approx.)** | **~$100/month at minimum load** |

To reduce cost for development:
- Use a single NAT Gateway (`aws_nat_gateway.main[0]` in all private route tables)
- Disable Container Insights (`containerInsights = "disabled"`)
- Reduce `desired_count = 1` and `min_tasks = 1` (loses HA)

---

## Prerequisites

- AWS account with permissions to create VPC, ECS, ECR, DynamoDB, IAM, ALB resources
- Terraform >= 1.9 (1.10 for native S3 locking)
- Docker Desktop or Docker Engine
- Python 3.12
- AWS CLI v2 configured with credentials
- GitHub account (for CI/CD)

---

## Local development

```bash
# Clone the repository
git clone <repo-url>
cd lexiops

# Install Python dependencies
cd application
pip install -r requirements.txt -r requirements-dev.txt
```

---

## Running application tests

```bash
# From the repository root
PYTHONPATH=application pytest -q application/tests

# With verbose output
PYTHONPATH=application pytest -v application/tests
```

Tests mock DynamoDB — no AWS credentials or network access required.

---

## Building and running Docker locally

```bash
# Build
docker build -t lexiops-api:local -f application/Dockerfile application/

# Run (no real DynamoDB — health endpoint works, /ready returns 503)
docker run --rm -p 8000:8000 \
  -e AWS_REGION=us-west-1 \
  -e DYNAMODB_TABLE=lexiops-operations-dev \
  lexiops-api:local

# Check health
curl http://localhost:8000/health
```

---

## Creating Terraform bootstrap resources

```bash
# 1. State bucket (run once)
cd terraform/bootstrap/state
terraform init
terraform apply
terraform output state_bucket_name  # copy this value

# 2. Update backend in terraform/main.tf
# Replace REPLACE_WITH_YOUR_STATE_BUCKET with the bucket name

# 3. ECR repository (run once)
cd ../ecr
terraform init
terraform apply
terraform output repository_url     # copy this value
```

---

## Pushing the Docker image

```bash
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION=us-west-1
ECR_REPO=${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/lexiops

# Authenticate
aws ecr get-login-password --region $AWS_REGION | \
  docker login --username AWS --password-stdin \
  ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com

# Build and push
IMAGE_TAG=$(git rev-parse --short HEAD)
docker build -t ${ECR_REPO}:${IMAGE_TAG} -f application/Dockerfile application/
docker push ${ECR_REPO}:${IMAGE_TAG}
```

---

## Provisioning the main infrastructure

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set container_image to the ECR URI from the push step

terraform init   # will connect to S3 backend
terraform plan
# Review the plan carefully before applying
terraform apply
```

After apply, note the outputs:
```bash
terraform output alb_dns_name     # your API endpoint
terraform output ecs_cluster_name # for GitHub Actions variables
terraform output ecs_service_name
```

---

## Deploying application updates

Via GitHub Actions (recommended):
1. Push code to main — CI runs tests and builds the image
2. Go to **Actions → Deploy → Run workflow** and select the environment

Via CLI:
```bash
IMAGE_TAG=$(git rev-parse HEAD)
docker build -t ${ECR_REPO}:${IMAGE_TAG} -f application/Dockerfile application/
docker push ${ECR_REPO}:${IMAGE_TAG}

# Update the terraform variable and apply
# Or use the AWS CLI to register a new task definition revision and update the service
```

---

## Testing high availability

```bash
# Verify tasks are spread across both AZs
aws ecs describe-tasks \
  --cluster lexiops-dev \
  --tasks $(aws ecs list-tasks --cluster lexiops-dev --query taskArns --output text) \
  --query 'tasks[].{Task:taskArn,AZ:availabilityZone}'
```

The ALB will continue serving from healthy tasks in the remaining AZ if one AZ fails.

---

## Testing autoscaling

The autoscaling target fires at 60% average CPU. To observe it:
```bash
# Watch the service desired count
watch -n 10 'aws ecs describe-services \
  --cluster lexiops-dev \
  --services lexiops-dev \
  --query "services[0].{Running:runningCount,Desired:desiredCount}"'
```

Generate load (e.g., with `hey` or `wrk`) and observe the task count increase.

---

## Monitoring application health

```bash
# Tail application logs
aws logs tail /ecs/lexiops-dev --follow

# Logs Insights query — recent errors
aws logs start-query \
  --log-group-name /ecs/lexiops-dev \
  --start-time $(date -d '1 hour ago' +%s) \
  --end-time $(date +%s) \
  --query-string 'fields @timestamp, @message | filter @message like /ERROR/'

# ALB target health
aws elbv2 describe-target-health \
  --target-group-arn $(terraform -chdir=terraform output -raw alb_target_group_arn 2>/dev/null)
```

---

## Troubleshooting common problems

**Tasks not starting**
```bash
aws ecs describe-tasks --cluster lexiops-dev \
  --tasks $(aws ecs list-tasks --cluster lexiops-dev --query taskArns --output text) \
  --query 'tasks[].{Status:lastStatus,StopReason:stoppedReason}'
```

**Health checks failing**
- Ensure the ECS security group allows outbound 443 (for DynamoDB/ECR)
- Check `/ready` — if DynamoDB is unreachable it returns 503
- Verify `DYNAMODB_TABLE` env var matches the created table name

**Image pull failures**
- Check the ECS execution role has `AmazonECSTaskExecutionRolePolicy` attached
- Verify ECR authentication: `aws ecr get-authorization-token`
- Confirm the image tag exists: `aws ecr list-images --repository-name lexiops`

**Terraform init fails on the backend**
- Run `terraform init -backend=false` for local validation
- Ensure the state bucket name in `main.tf` matches the created bucket

**GitHub Actions OIDC failures**
- Verify the trust policy `sub` condition matches the exact repository path
- Confirm the OIDC provider is configured in the AWS account
- Check `token.actions.githubusercontent.com:aud = sts.amazonaws.com`

---

## Cleanup and resource destruction

```bash
# Destroy the main infrastructure first (ECS, ALB, VPC, etc.)
cd terraform
terraform destroy

# Then destroy the ECR repository (empty it first)
aws ecr batch-delete-image --repository-name lexiops \
  --image-ids $(aws ecr list-images --repository-name lexiops \
    --query 'imageIds[*]' --output json) 2>/dev/null || true

cd bootstrap/ecr
terraform destroy

# The state bucket has prevent_destroy = true — remove manually if needed
# aws s3 rb s3://<bucket-name> --force
# cd ../state && terraform destroy  (after removing prevent_destroy)
```

**WARNING:** Destroying the state bucket before destroying other resources will leave orphaned AWS resources with no Terraform state. Always destroy in the order above.

---

## Interview discussion points

1. **VPC design**: why public and private subnets, what lives where, and why tasks must not have public IPs.
2. **IAM separation**: the difference between the execution role and the task role, and what least-privilege means in practice.
3. **ECS autoscaling vs EC2 ASG**: Fargate task scaling with Application Auto Scaling, not instance scaling with `aws_autoscaling_group`.
4. **GitHub OIDC**: how short-lived credentials replace long-lived access keys and how the trust condition restricts which workloads can assume the role.
5. **Deployment circuit breaker**: how it detects a bad deployment and triggers an automatic rollback to the last healthy task definition revision.
6. **Two NAT Gateways**: the availability vs cost trade-off and how per-AZ routing reduces cross-AZ data transfer charges.
7. **Terraform state bootstrap**: why the state bucket cannot be created by the same configuration that uses it, and the two-step bootstrap sequence.
8. **Secrets Management**: why `API_KEY` is not in the container definition's `environment` block, and how `secrets` + Secrets Manager injection works.
9. **PreToolUse hook limitations**: why the Python guardrail is a soft control and what real security requires (IAM, OS isolation, human approval).
10. **Health check separation**: the difference between the ALB target group health check and the ECS container-level health check, and why both are needed.

---

## Future improvements

- Add HTTPS with an ACM certificate and CNAME validation
- Add a custom domain with Route 53 alias record to the ALB
- Enable ALB access logs to S3 for security analysis
- Add VPC Flow Logs for network-level troubleshooting
- Add a WAF WebACL to the ALB for rate limiting and OWASP protection
- Add memory-based autoscaling policy alongside CPU
- Implement a DynamoDB GSI on `branch_id` for branch-level queries
- Add a GET /operations endpoint with pagination and filtering
- Add structured JSON logging with request correlation IDs
- Implement a staging environment with a separate `terraform.tfvars`
- Pin GitHub Actions to full commit SHAs for supply chain security
- Add SAST scanning (Bandit for Python, Checkov for Terraform)
- Add AWS Config rules for ongoing compliance checks
