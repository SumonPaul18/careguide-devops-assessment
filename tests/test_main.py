"""
Unit tests for Flask endpoints.
Run with: pytest tests/ -v
"""
import sys
from pathlib import Path

# app/ ফোল্ডারকে Python path-এ যোগ করি
sys.path.insert(0, str(Path(__file__).parent.parent / "app"))

import pytest
from main import app


@pytest.fixture
def client():
    """Test client তৈরি করি।"""
    app.config["TESTING"] = True
    with app.test_client() as client:
        yield client


def test_home_endpoint(client):
    """Root endpoint সঠিক response দিচ্ছে কি না।"""
    response = client.get("/")
    assert response.status_code == 200
    
    data = response.get_json()
    assert data["message"] == "Hello from DevOps Task!"
    assert data["status"] == "running"
    assert "version" in data


def test_health_endpoint(client):
    """Health endpoint 200 return করছে কি না।"""
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json()["status"] == "healthy"


def test_metrics_endpoint(client):
    """Metrics endpoint Prometheus format-এ data দিচ্ছে কি না।"""
    response = client.get("/metrics")
    assert response.status_code == 200
    # Prometheus format-এ HELP বা TYPE থাকে
    assert b"http_requests_total" in response.data or b"HELP" in response.data


def test_invalid_endpoint_returns_404(client):
    """অজানা endpoint 404 দিচ্ছে কি না।"""
    response = client.get("/nonexistent")
    assert response.status_code == 404
