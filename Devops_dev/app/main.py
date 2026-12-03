import time

from fastapi import FastAPI, Request
from fastapi.responses import Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = FastAPI(title="Observability App")

REQUEST_COUNT = Counter(
    "app_requests_total",
    "Total number of HTTP requests",
    ["method", "path", "status"],
)
REQUEST_LATENCY = Histogram(
    "app_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
)

# Probes and scrapes run constantly; keep them out of the business metrics.
EXCLUDED_PATHS = {"/metrics", "/health"}


@app.middleware("http")
async def record_metrics(request: Request, call_next):
    start = time.perf_counter()
    response = await call_next(request)

    # Use the route template (e.g. /items/{id}), not the raw URL, so each
    # distinct URL does not create a new time series.
    route = request.scope.get("route")
    path = route.path if route else "unmatched"

    if path not in EXCLUDED_PATHS:
        REQUEST_COUNT.labels(request.method, path, str(response.status_code)).inc()
        REQUEST_LATENCY.labels(request.method, path).observe(time.perf_counter() - start)
    return response


@app.get("/")
def read_root():
    return {"message": "Observability Project Running"}


@app.get("/health")
def health_check():
    return {"status": "healthy"}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
