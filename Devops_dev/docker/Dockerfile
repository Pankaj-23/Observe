# Build context is Devops_dev/ :
#   docker build -f docker/Dockerfile -t observability-app .
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# Install dependencies first so this layer is cached when only code changes.
COPY app/requirements.txt .
RUN pip install -r requirements.txt

COPY app/ .

# Run as an unprivileged user (UID matches runAsNonRoot in deployment.yaml).
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin appuser
USER 10001

EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
