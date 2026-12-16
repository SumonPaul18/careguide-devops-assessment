# =============================================================================
# Multi-stage Dockerfile for production
# Final image size: ~130MB (distroless)
# =============================================================================

# ---------- Stage 1: Builder ----------
# Install dependencies in an isolated stage
FROM python:3.11.9-slim-bookworm AS builder

WORKDIR /build

# ✅ Add this line to update OS packages and install security fixes
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*

# Copy only requirements first to leverage Docker layer caching
COPY requirements.txt .

# Install dependencies to a specific prefix
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt


# ---------- Stage 2: Final Runtime Image ----------
# Use distroless image for minimal attack surface
FROM gcr.io/distroless/python3-debian12@sha256:2fdb05402a2cf21cf78fdb3ba4c5db167241e9e498140f5bf689d7efb773731f
# OCI Standard Labels for metadata
LABEL org.opencontainers.image.title="CareGuide DevOps Assessment App"
LABEL org.opencontainers.image.description="Flask microservice with observability"
LABEL org.opencontainers.image.version="1.0.0"
LABEL org.opencontainers.image.authors="Sumon Paul <sumonpaul461@gmail.com>"
LABEL org.opencontainers.image.source="https://github.com/SumonPaul18/careguide-devops-assessment"

WORKDIR /app

# Copy installed dependencies from the builder stage
COPY --from=builder /install /usr/local

# Copy application source code
COPY main.py .

# Set PYTHONPATH so distroless python can find packages in /usr/local
ENV PYTHONPATH="/usr/local/lib/python3.11/site-packages:/usr/local/lib/python3.11/dist-packages"

# Distroless images use a non-root user by default
USER nonroot

EXPOSE 8080

# Health check to verify application responsiveness
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8080/health')"]

# Production-grade startup command using Gunicorn
CMD ["-m", "gunicorn", \
     "--bind", "0.0.0.0:8080", \
     "--workers", "2", \
     "--timeout", "120", \
     "--access-logfile", "-", \
     "--error-logfile", "-", \
     "main:app"]