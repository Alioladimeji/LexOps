"""Tests for the LexiOps API health and operational-record endpoints.

These tests patch `main.get_table` so they run without an AWS account or
network access. Run with:

    PYTHONPATH=application pytest -q application/tests
"""

import sys
from pathlib import Path
from unittest.mock import MagicMock, patch

# Make the application importable when tests run from the repo root.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_health_returns_200():
    response = client.get("/health")
    assert response.status_code == 200


def test_health_response_body():
    response = client.get("/health")
    body = response.json()
    assert body["status"] == "healthy"
    assert body["service"] == "lexiops-api"


def test_ready_when_dynamodb_available():
    """Readiness should return 200 when DynamoDB is reachable."""
    mock_table = MagicMock()
    mock_table.load.return_value = None

    with patch("main.get_table", return_value=mock_table):
        response = client.get("/ready")

    assert response.status_code == 200
    assert response.json()["status"] == "ready"


def test_ready_when_dynamodb_unavailable():
    """Readiness should return 503 and not leak internal details."""
    mock_table = MagicMock()
    mock_table.load.side_effect = Exception("ConnectionError: boom")

    with patch("main.get_table", return_value=mock_table):
        response = client.get("/ready")

    assert response.status_code == 503
    assert "boom" not in response.text.lower()


def test_create_operation_success():
    """POST /operations should create and return a new record."""
    mock_table = MagicMock()
    mock_table.put_item.return_value = {}

    with patch("main.get_table", return_value=mock_table):
        response = client.post(
            "/operations",
            json={
                "branch_id": "branch-london-01",
                "operation_type": "AUDIT",
                "description": "Annual compliance audit",
            },
        )

    assert response.status_code == 201
    body = response.json()
    assert body["branch_id"] == "branch-london-01"
    assert body["operation_type"] == "AUDIT"
    assert "operation_id" in body
    assert "created_at" in body


def test_create_operation_missing_fields():
    """POST /operations should reject incomplete payloads with 422."""
    response = client.post("/operations", json={"branch_id": "branch-01"})
    assert response.status_code == 422


def test_create_operation_with_metadata():
    """POST /operations should accept optional metadata."""
    mock_table = MagicMock()
    mock_table.put_item.return_value = {}

    with patch("main.get_table", return_value=mock_table):
        response = client.post(
            "/operations",
            json={
                "branch_id": "branch-london-01",
                "operation_type": "REVIEW",
                "description": "Quarterly review",
                "metadata": {"priority": "high", "owner": "alice"},
            },
        )

    assert response.status_code == 201
    assert response.json()["metadata"] == {"priority": "high", "owner": "alice"}


def test_get_operation_found():
    """GET /operations/{id} should return the operation when it exists."""
    mock_table = MagicMock()
    mock_table.get_item.return_value = {
        "Item": {
            "operation_id": "test-id-001",
            "branch_id": "branch-london-01",
            "operation_type": "REVIEW",
            "description": "Quarterly review",
            "created_at": "2026-01-15T10:00:00+00:00",
        }
    }

    with patch("main.get_table", return_value=mock_table):
        response = client.get("/operations/test-id-001")

    assert response.status_code == 200
    assert response.json()["operation_id"] == "test-id-001"


def test_get_operation_not_found():
    """GET /operations/{id} should return 404 for non-existent records."""
    mock_table = MagicMock()
    mock_table.get_item.return_value = {}

    with patch("main.get_table", return_value=mock_table):
        response = client.get("/operations/does-not-exist")

    assert response.status_code == 404


def test_get_operation_dynamodb_error():
    """GET /operations/{id} should return 500 without leaking internals."""
    mock_table = MagicMock()
    mock_table.get_item.side_effect = Exception("ConnectionError: boom")

    with patch("main.get_table", return_value=mock_table):
        response = client.get("/operations/test-id-001")

    assert response.status_code == 500
    assert "boom" not in response.text.lower()
