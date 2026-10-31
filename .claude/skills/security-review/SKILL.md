# Security Review Skill

When invoked, perform a structured security review of the LexiOps project.
Focus on IAM, secrets, network isolation, container security, and CI/CD.

## 1. IAM permissions

- Is the ECS execution role separate from the ECS task role?
- Does the execution role use only the AWS-managed ECS task execution policy plus scoped Secrets Manager access?
- Is the Secrets Manager permission scoped to a specific secret ARN, not `*`?
- Does the task role grant only `dynamodb:DescribeTable`, `dynamodb:GetItem`, `dynamodb:PutItem`?
- Is the DynamoDB resource restricted to the specific table ARN, not `*`?
- Are there any wildcard (`*`) actions or resources in any IAM policy?
- Does any role grant `AdministratorAccess` or `iam:PassRole` to `*`?

## 2. Secrets handling

- Are there any plaintext secrets, API keys, or passwords in:
  - `*.tf` files
  - `*.tfvars` files
  - container definitions
  - GitHub workflow YAML
  - Python source
- Is the API key injected via Secrets Manager (`secrets` block in the task definition), not via `environment`?
- Is `api_secret_arn` defaulted to empty and only set when a real secret exists?
- Is `.gitignore` configured to exclude `*.tfvars`, `.env`, `*.pem`, `*.key`?
- Does the README warn against committing secrets?

## 3. Security groups

- Is the ECS container port (8000) never open to `0.0.0.0/0`?
- Does the ALB accept only ports 80 and 443 from the internet?
- Does ALB egress restrict to port 8000 on the ECS security group?
- Does ECS egress allow only port 443 (HTTPS) for AWS API calls?
- Is there any ingress rule allowing SSH (22) or RDP from the internet?

## 4. Network isolation

- Are ECS tasks deployed to private subnets?
- Is `assign_public_ip = false` set on the ECS service network configuration?
- Are public subnets used only for the ALB (and NAT Gateways)?
- Is the VPC DNS support and hostnames enabled?

## 5. Container security

- Does the Dockerfile run as a non-root user?
- Is the container not privileged?
- Are there no secrets baked into the image?
- Is the image based on a slim Python image, not a bloated base?
- Are dev/test dependencies excluded from the production image?
- Does ECR have image scanning on push enabled?
- Are ECR image tags immutable?

## 6. GitHub OIDC trust

- Is the deploy role's trust policy restricted to a specific GitHub repository?
- Is the subject condition scoped to a specific branch (not `*` or `repo:*`)?
- Example of a correct subject claim:
  ```
  "repo:your-org/lexiops:ref:refs/heads/main"
  ```
- Is `sub` used (not just `aud`) in the trust policy condition?
- Are the permissions on the role scoped to ECR and ECS only?

## 7. CI/CD permissions

- Does the CI workflow use `permissions: contents: read`?
- Does the deploy workflow use `permissions: { contents: read, id-token: write }`?
- Are there any stored AWS access keys as GitHub secrets?
- Are GitHub Actions pinned to specific versions (and ideally commit SHAs for production)?
- Is the deploy workflow triggered manually (`workflow_dispatch`), not automatically on push?

## 8. Terraform state

- Is the state bucket encrypted (SSE)?
- Is public access blocked on the state bucket?
- Is versioning enabled on the state bucket?
- Is object ownership set to `BucketOwnerEnforced` (ACLs disabled)?
- Is `prevent_destroy` set on the state bucket?
- Are state files (`*.tfstate`, `*.tfstate.backup`) in `.gitignore`?

## 9. Bootstrap separation

- Are ECR and state bucket in separate bootstrap configs (not in the main stack)?
- Does the main stack reference the existing ECR repository rather than creating it?
- Does the backend block use a placeholder, not a committed real bucket name?

## 10. Guardrails

- Is `scripts/guardrails/pre_tool_use.py` present and registered in `.claude/settings.json`?
- Does the hook fail closed on parse errors?
- Does the hook block `terraform apply`, `terraform destroy`, `terraform state`, and secret retrieval?
- Does the documentation honestly state the hook's limitations?

## Report format

Report each finding as:
- **Severity**: Critical / High / Medium / Low / Informational
- **File**: path:line
- **Finding**: one sentence
- **Recommendation**: how to fix

End with an overall security posture summary.
