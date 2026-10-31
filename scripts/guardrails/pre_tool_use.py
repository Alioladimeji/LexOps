#!/usr/bin/env python3
"""LexiOps PreToolUse guardrail.

Inspects Bash commands before they run and blocks clearly prohibited
infrastructure-changing operations. Registered in .claude/settings.json under
the PreToolUse hook for the Bash matcher.

LIMITATIONS (read before relying on this hook):

  * Local-only. It only inspects commands Claude Code tries to run through the
    Bash tool. It does not affect AWS API calls made any other way (boto3 in a
    Python script, the AWS console, a CI/CD pipeline, or a shell the user opens
    outside Claude Code).
  * Heuristic, not cryptographic. It matches patterns with regular expressions.
    A creative command (base64 decoding, shell aliases, env-variable indirection,
    subshells, heredocs) can evade it. This is a soft guardrail, not a security
    boundary.
  * Fail-closed only for parse failures. When the input JSON cannot be parsed,
    the command is blocked. When the command parses but does not match a
    prohibited pattern, it is allowed — including commands the hook did not
    anticipate.
  * Not a substitute for IAM. Real enforcement comes from least-privilege IAM
    roles, OS-level isolation, and human-controlled credentials. The hook is a
    last-chance check for the most obvious dangerous commands.

The agent must never claim that this hook provides complete security.
"""

import json
import re
import sys

# (pattern, human-readable reason). Patterns are matched case-insensitively
# against the full command string.
BLOCKED_PATTERNS = [
    # Terraform state-mutating operations
    (r"\bterraform\s+apply\b", "terraform apply — run via the CI/CD pipeline instead"),
    (r"\bterraform\s+destroy\b", "terraform destroy — requires explicit human approval"),
    (r"\bterraform\s+import\b", "terraform import — state mutations require review"),
    (r"\bterraform\s+state\b", "terraform state — state mutations require review"),
    (r"\bterraform\s+force-unlock\b", "terraform force-unlock — requires explicit human approval"),
    (r"\bterraform\s+refresh\b", "terraform refresh — state mutations require review"),

    # Destructive IAM operations
    (r"\baws\s+iam\s+(create|delete|attach|detach|put|add|remove|update)-", "destructive IAM operation"),

    # Secret retrieval / mutation
    (r"\baws\s+secretsmanager\s+get-secret-value\b", "secret retrieval blocked"),
    (r"\baws\s+secretsmanager\s+(create|put|delete|rotate)-secret", "secret mutation requires review"),

    # Force-push / destructive git operations
    (r"\bgit\s+push\s+(-f|--force)\b", "force-push blocked"),
    (r"\bgit\s+reset\s+--hard\b", "git reset --hard is destructive"),
    (r"\bgit\s+clean\s+-[a-z]*f", "git clean -f is destructive"),

    # Resource deletion that the pipeline should handle, not an agent
    (r"\baws\s+s3\s+rb\b", "S3 bucket deletion blocked"),
    (r"\baws\s+s3\s+rm\b.*--recursive", "recursive S3 deletion blocked"),
    (r"\baws\s+dynamodb\s+delete-table\b", "DynamoDB table deletion blocked"),
    (r"\baws\s+ecs\s+delete-(cluster|service)\b", "ECS resource deletion blocked"),

    # Recursive rm on the filesystem
    (r"\brm\s+-rf?\s+/", "recursive delete from root is destructive"),
]


def main() -> None:
    # Read the tool-use payload from stdin (provided by Claude Code).
    try:
        raw = sys.stdin.read()
        payload = json.loads(raw)
    except (json.JSONDecodeError, ValueError):
        # Fail closed: if we cannot parse the input, block the command.
        print(json.dumps({
            "decision": "block",
            "reason": "guardrail: could not parse tool input — failing closed",
        }))
        sys.exit(0)

    tool_name = payload.get("tool_name", "")
    tool_input = payload.get("tool_input", {})

    # Only inspect Bash commands. Other tools (Read, Edit, Write) are not gated here.
    if tool_name != "Bash":
        print(json.dumps({"decision": "allow"}))
        sys.exit(0)

    command = tool_input.get("command", "")
    if not isinstance(command, str):
        print(json.dumps({"decision": "allow"}))
        sys.exit(0)

    for pattern, reason in BLOCKED_PATTERNS:
        if re.search(pattern, command, re.IGNORECASE):
            print(json.dumps({
                "decision": "block",
                "reason": f"guardrail: {reason}",
            }))
            sys.exit(0)

    # No pattern matched — allow the command to proceed.
    print(json.dumps({"decision": "allow"}))


if __name__ == "__main__":
    main()
