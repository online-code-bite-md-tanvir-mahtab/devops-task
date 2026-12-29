import json
import logging
import os
import sys
import time
from contextlib import asynccontextmanager
from datetime import UTC, datetime

import uvicorn
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

PORT = int(os.getenv("PORT", "8080"))
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO").upper()
ENVIRONMENT = os.getenv("ENVIRONMENT", "local")
VERSION = os.getenv("APP_VERSION", "0.1.0")
DEBUG_ENDPOINTS = os.getenv("ENABLE_DEBUG_ENDPOINTS", "false").lower() == "true"


class JsonFormatter(logging.Formatter):
    def format(self, record):
        entry = {
            "timestamp": datetime.now(UTC).isoformat(),
            "level": record.levelname,
            "message": record.getMessage(),
            "environment": ENVIRONMENT,
            "version": VERSION,
            **getattr(record, "fields", {}),
        }
        if record.exc_info:
            entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(entry)


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
logging.basicConfig(level=LOG_LEVEL, handlers=[handler], force=True)
log = logging.getLogger("app")

REQUESTS = Counter("http_requests_total", "HTTP requests", ["method", "path", "status"])
ERRORS = Counter("http_errors_total", "HTTP 5xx responses", ["method", "path"])
LATENCY = Histogram("http_request_duration_seconds", "Request latency", ["method", "path"])
METHODS = {"GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"}


@asynccontextmanager
async def lifespan(_app):
    log.info("application started")
    yield
    log.info("application shutting down")


app = FastAPI(lifespan=lifespan)


@app.middleware("http")
async def observe(request: Request, call_next):
    start = time.perf_counter()
    try:
        response = await call_next(request)
    except Exception:
        log.exception("unhandled error")
        response = JSONResponse({"error": "internal server error"}, status_code=500)
    duration = time.perf_counter() - start
    # Route templates and a fixed method list keep metric cardinality bounded.
    route = request.scope.get("route")
    path = route.path if route else "unmatched"
    method = request.method if request.method in METHODS else "OTHER"
    status = response.status_code
    REQUESTS.labels(method, path, status).inc()
    LATENCY.labels(method, path).observe(duration)
    if status >= 500:
        ERRORS.labels(method, path).inc()
    log.log(
        logging.ERROR if status >= 500 else logging.INFO,
        "request completed",
        extra={"fields": {"method": method, "path": path, "status": status,
                          "duration_ms": round(duration * 1000, 2)}},
    )
    return response


@app.get("/")
def root():
    return {"message": "Hello from DevOps Task!", "status": "running", "version": VERSION}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


if DEBUG_ENDPOINTS:
    # Used to create an error spike when testing dashboards and alerts.
    @app.get("/error")
    def error():
        raise RuntimeError("deliberate test error")


if __name__ == "__main__":
    # uvicorn handles SIGTERM: stop accepting, finish in-flight requests, exit.
    uvicorn.run(app, host="0.0.0.0", port=PORT, log_config=None,
                access_log=False, timeout_graceful_shutdown=20)
