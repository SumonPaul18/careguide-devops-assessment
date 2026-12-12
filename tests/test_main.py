"""
Unit tests for Flask endpoints.
Run with: pytest tests/ -v
"""
import sys
from pathlib import Path

# Add app directory to Python path
sys.path.insert(0, str(Path(__file__).parent.parent / "app"))

import pytest
from main import app


@pytest.fixture
def client():
    """Create a test client for the Flask app."""
    app.config["TESTING"] = True
    with app.test_client() as client:
        yield client


def test_home_endpoint(client):
    """Verify root endpoint returns correct payload."""
    response = client.get("/")
    assert response.status_code == 200
    
    data = response.get_json()
    assert data["message"] == "Hello from DevOps Task!"
    assert data["status"] == "running"
    assert "version" in data


def test_health_endpoint(client):
    """Verify health endpoint returns 200 OK."""
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json()["status"] == "healthy"


def test_metrics_endpoint(client):
    """Verify metrics endpoint returns Prometheus format data."""
    response = client.get("/metrics")
    assert response.status_code == 200
    # Check for standard Prometheus output markers
    assert b"http_requests_total" in response.data or b"HELP" in response.data


def test_invalid_endpoint_returns_404(client):
    """Verify unknown endpoints return 404 Not Found."""
    response = client.get("/nonexistent")
    assert response.status_code == 404