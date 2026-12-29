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
## Observability
Stack: Prometheus, Grafana, Loki, Alloy, Node Exporter and cAdvisor.

    cp .env.example .env    # set your own Grafana password
    docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d --build

Open http://localhost:3000, log in as `admin` and go to Dashboards.
Alert thresholds, log labels and container privileges: [docs/observability.md](docs/observability.md).

### Application
![Application dashboard](docs/application.png)

### Host
![Host dashboard](docs/host.png)

### Containers
![Containers dashboard](docs/containers.png)

The Containers dashboard showed Grafana near its 512 MB memory limit, so I raised it to 1 GB.

### Investigating an error spike
1. On the Application dashboard, find when the error ratio rose and zoom into that time.
2. Use "Errors by path" to find the failing route.
3. Filter the logs: `{service="app", level="ERROR"}`, then read the exception.
4. Check the Host and Containers dashboards for resource pressure at the same time.

## Dashboards
![Application](docs/application.png)
![Containers](docs/containers.png)
![Host](docs/host.png)


## Kubernetes rolling update and rollback
Setup and manifests: [k8s/README.md](k8s/README.md). A pod in the cluster sent
requests to the Service throughout.

```
$ kubectl -n devops-task set image deploy/app app=devops-task:0.2.0
deployment.apps/app image updated
$ kubectl -n devops-task rollout status deploy/app
deployment "app" successfully rolled out
$ kubectl -n devops-task logs loop --tail=1
{"message":"Hello from DevOps Task!","status":"running","version":"0.2.0"}

$ kubectl -n devops-task rollout undo deploy/app
deployment.apps/app rolled back
$ kubectl -n devops-task rollout status deploy/app
deployment "app" successfully rolled out
$ kubectl -n devops-task logs loop --tail=1
{"message":"Hello from DevOps Task!","status":"running","version":"0.1.0"}

$ kubectl -n devops-task logs loop | grep -c FAILED
0
```