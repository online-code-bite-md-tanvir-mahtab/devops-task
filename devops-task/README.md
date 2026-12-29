# DevOps Task

## Run locally
    docker compose up --build -d
    curl http://localhost:8080/health

## Test
    python3 -m venv .venv && . .venv/bin/activate
    pip install -r requirements-dev.txt
    ruff check . && pytest --cov=app

## Configuration
| Variable | Default |
|---|---|
| PORT | 8080 (compose maps 8080) |
| LOG_LEVEL | INFO |
| ENVIRONMENT | local |
| ENABLE_DEBUG_ENDPOINTS | false (`/error`, for alert testing) |

## Image size
TODO: run `docker images devops-task:local` and record the result.
