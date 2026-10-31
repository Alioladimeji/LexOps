"""LexiOps API — Enterprise Operations Management service.

Exposes health, readiness and operational-record endpoints backed by DynamoDB.
Configuration is read from environment variables; AWS credentials are never
hardcoded and are expected to come from the ECS task role at runtime.
"""

import logging
import os
import uuid
from datetime import datetime, timezone
from typing import Optional

import boto3
from botocore.exceptions import ClientError
from fastapi import FastAPI, HTTPException, status
from pydantic import BaseModel, Field

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

AWS_REGION = os.environ.get("AWS_REGION", "us-west-1")
DYNAMODB_TABLE = os.environ.get("DYNAMODB_TABLE", "lexiops-operations-dev")

# Avoid logging at INFO by default in production; keep warnings visible.
logging.basicConfig(level=logging.WARNING)
logger = logging.getLogger("lexiops")

app = FastAPI(
    title="LexiOps API",
    description="Enterprise Operations Management API",
    version="1.0.0",
)


def get_table():
    """Return the DynamoDB table resource. Re-created per request so that
    unit tests can patch this function cleanly."""
    dynamodb = boto3.resource("dynamodb", region_name=AWS_REGION)
    return dynamodb.Table(DYNAMODB_TABLE)


# ---------------------------------------------------------------------------
# Schemas
# ---------------------------------------------------------------------------


class OperationCreate(BaseModel):
    """Payload for creating a new operational record."""

    branch_id: str = Field(..., min_length=1, max_length=100)
    operation_type: str = Field(..., min_length=1, max_length=100)
    description: str = Field(..., min_length=1, max_length=1000)
    metadata: Optional[dict] = Field(default=None)


class OperationResponse(BaseModel):
    """Operational record returned to the client."""

    operation_id: str
    branch_id: str
    operation_type: str
    description: str
    metadata: Optional[dict] = None
    created_at: str


# ---------------------------------------------------------------------------
# Health and readiness
# ---------------------------------------------------------------------------


@app.get("/health")
def health():
    """Liveness check — confirms the process is running. Does not touch AWS."""
    return {"status": "healthy", "service": "lexiops-api"}


@app.get("/ready")
def ready():
    """Readiness check — verifies DynamoDB connectivity.

    Internal exception details are never exposed to the client. A 503 signals
    the service is not ready to serve traffic, which the ALB can act on.
    """
    try:
        table = get_table()
        table.load()  # Calls DescribeTable — cheapest connectivity probe
    except Exception:
        # Log the type only, never the message, to avoid leaking internals.
        logger.warning("Readiness check failed: DynamoDB unreachable")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Service not ready",
        )
    return {"status": "ready", "service": "lexiops-api"}


# ---------------------------------------------------------------------------
# Operational records
# ---------------------------------------------------------------------------


@app.post("/operations", response_model=OperationResponse, status_code=201)
def create_operation(payload: OperationCreate):
    """Create a new operational record in DynamoDB."""
    operation_id = str(uuid.uuid4())
    created_at = datetime.now(timezone.utc).isoformat()

    item = {
        "operation_id": operation_id,
        "branch_id": payload.branch_id,
        "operation_type": payload.operation_type,
        "description": payload.description,
        "created_at": created_at,
    }
    if payload.metadata is not None:
        item["metadata"] = payload.metadata

    try:
        table = get_table()
        table.put_item(Item=item)
    except (ClientError, Exception) as exc:
        logger.error("Failed to create operation: %s", type(exc).__name__)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to create operation record",
        )

    return OperationResponse(**item)


@app.get("/operations/{operation_id}", response_model=OperationResponse)
def get_operation(operation_id: str):
    """Retrieve a single operational record by ID."""
    try:
        table = get_table()
        response = table.get_item(Key={"operation_id": operation_id})
    except (ClientError, Exception) as exc:
        logger.error("Failed to retrieve operation: %s", type(exc).__name__)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to retrieve operation record",
        )

    item = response.get("Item")
    if not item:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Operation not found",
        )

    return OperationResponse(**item)
