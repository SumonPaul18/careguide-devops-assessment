"""
Care Guide BD - DevOps Assessment
A simple Flask microservice with observability built-in.
"""
import logging
import os
import signal
import sys
import time

from flask import Flask, jsonify, request, Response
from prometheus_client import (
    Counter,
    Histogram,
    generate_latest,
    CONTENT_TYPE_LATEST,
)
from pythonjsonlogger import jsonlogger


# ============================================================================
# Configuration - Loaded from environment variables (12-Factor App)
# ============================================================================
APP_PORT = int(os.getenv("APP_PORT", "8080"))
APP_ENV = os.getenv("APP_ENV", "development")
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO").upper()


# ============================================================================
# Logging Setup - JSON format for easy parsing by Loki/ELK
# ============================================================================
def setup_logger():
    logger = logging.getLogger("careguide-app")
    logger.setLevel(LOG_LEVEL)
    
    handler = logging.StreamHandler(sys.stdout)
    formatter = jsonlogger.JsonFormatter(
        "%(asctime)s %(levelname)s %(name)s %(message)s",
        datefmt="%Y-%m-%dT%H:%M:%S"
    )
    handler.setFormatter(formatter)
    
    if not logger.handlers:
        logger.addHandler(handler)
    
    return logger


logger = setup_logger()


# ============================================================================
# Prometheus Metrics Definition
# ============================================================================
HTTP_REQUESTS = Counter(
    "http_requests_total",
    "Total HTTP requests",
    ["method", "endpoint", "status"]
)

HTTP_LATENCY = Histogram(
    "http_request_duration_seconds",
    "Request latency in seconds",
    ["method", "endpoint"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0)
)

HTTP_ERRORS = Counter(
    "http_errors_total",
    "Total HTTP errors (4xx and 5xx)",
    ["method", "endpoint", "status"]
)


# ============================================================================
# Flask Application
# ============================================================================
app = Flask(__name__)


@app.before_request
def before_request():
    """Record start time to calculate request latency."""
    request.start_time = time.time()


@app.after_request
def after_request(response):
    """Update metrics after each request is processed."""
    latency = time.time() - request.start_time
    
    HTTP_REQUESTS.labels(
        method=request.method,
        endpoint=request.path,
        status=response.status_code
    ).inc()
    
    HTTP_LATENCY.labels(
        method=request.method,
        endpoint=request.path
    ).observe(latency)
    
    if response.status_code >= 400:
        HTTP_ERRORS.labels(
            method=request.method,
            endpoint=request.path,
            status=response.status_code
        ).inc()
    
    return response


# ============================================================================
# Routes - Required endpoints for the assessment
# ============================================================================
@app.route("/")
def home():
    """Root endpoint - returns service information."""
    logger.info("Root endpoint accessed")
    return jsonify({
        "message": "Hello from DevOps Task!",
        "status": "running",
        "version": APP_VERSION
    })


@app.route("/health")
def health():
    """Health check endpoint for Kubernetes liveness/readiness probes."""
    return jsonify({"status": "healthy"}), 200


@app.route("/metrics")
def metrics():
    """Expose Prometheus metrics for monitoring."""
    data = generate_latest()
    return Response(data, mimetype=CONTENT_TYPE_LATEST)


# ============================================================================
# Graceful Shutdown Handler
# ============================================================================
def handle_sigterm(signum, frame):
    """Handle SIGTERM signal for graceful container shutdown."""
    logger.warning("Received SIGTERM, shutting down gracefully")
    sys.exit(0)


signal.signal(signal.SIGTERM, handle_sigterm)


# ============================================================================
# Entry Point
# ============================================================================
if __name__ == "__main__":
    logger.info(
        "Starting application",
        extra={
            "port": APP_PORT,
            "env": APP_ENV,
            "version": APP_VERSION
        }
    )
    app.run(host="0.0.0.0", port=APP_PORT, debug=(APP_ENV == "development"))