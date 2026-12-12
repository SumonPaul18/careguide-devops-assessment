# =============================================================================
# Multi-stage Dockerfile for production
# Final image size: ~130MB (distroless)
# =============================================================================

# ---------- Stage 1: Builder ----------
# Dependencies install stage - slim python image with build tools
FROM python:3.11.8-slim-bookworm AS builder

WORKDIR /build

# requirements.txt copy for (layer caching)
COPY requirements.txt .

# Dependencies install /install directory for final image copy
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt


# ---------- Stage 2: Final Runtime Image ----------
# Distroless image - minimal, secure, no shell
FROM gcr.io/distroless/python3-debian12

# OCI Standard Labels
LABEL org.opencontainers.image.title="CareGuide DevOps Assessment App"
LABEL org.opencontainers.image.description="Flask microservice with observability"
LABEL org.opencontainers.image.version="1.0.0"
LABEL org.opencontainers.image.authors="Sumon Paul <sumonpaul461@gmail.com>"
LABEL org.opencontainers.image.source="https://github.com/SumonPaul18/careguide-devops-assessment"

WORKDIR /app

# Builder stage from dependencies copy to final image
COPY --from=builder /install /usr/local

# Application code copy
COPY main.py .

# Distroless- default non-root user explicitly set
USER nonroot

EXPOSE 8080

# Health check - the container itself check 
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8080/health')"]

# Production-grade command with gunicorn
CMD ["-m", "gunicorn", \
     "--bind", "0.0.0.0:8080", \
     "--workers", "2", \
     "--timeout", "120", \
     "--access-logfile", "-", \
     "--error-logfile", "-", \
     "main:app"]
