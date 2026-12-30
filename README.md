# DevOps Task

A small FastAPI service with CI/CD, Terraform for AWS EC2, Kubernetes manifests, an
observability stack and a health script.

**AWS status:** the Terraform code and deploy job are written but have **not been applied
or run**, because phone verification failed on my AWS account. To test them in your
account, follow [infra/README.md](infra/README.md).

## Prerequisites
- Docker with Compose v2 (the monitoring stack expects a Linux host)
- Python 3.13 for tests
- minikube and kubectl for Kubernetes
- An AWS account and Terraform 1.10 or newer for the cloud part

## Architecture
```mermaid
flowchart LR
  dev[Commit / PR] --> ci[CI: lint, test, scan]
  ci --> main[Merge to main]
  main --> rel[Release: scan, multi-arch build]
  rel --> ghcr[(GHCR)]
  rel -->|OIDC + SSM| ec2[EC2 container]
  ghcr --> ec2
  ec2 --> cw[(CloudWatch Logs)]
```

```mermaid
flowchart LR
  img[Local image] --> mk[minikube: kubectl apply -k]
  mk --> dep[Deployment, 2+ replicas]
  cfg[ConfigMap, Secret] --> dep
  hpa[HPA] --> dep
  ing[Ingress / port-forward] --> svc[Service] --> dep
```

```mermaid
flowchart LR
  app[App] -->|/metrics| prom[Prometheus]
  node[Node Exporter] --> prom
  cad[cAdvisor] --> prom
  app -->|JSON logs| alloy[Alloy] --> loki[Loki]
  other[Other containers] --> alloy
  prom --> graf[Grafana]
  loki --> graf
```

## Run locally
    docker compose up --build -d
    curl http://localhost:8080/health

| Variable | Default |
|---|---|
| PORT | 8080 (compose expects 8080) |
| LOG_LEVEL | INFO |
| ENVIRONMENT | local |
| ENABLE_DEBUG_ENDPOINTS | false (`/error`, for alert testing) |

## Observability
    cp .env.example .env    # set your own Grafana password
    docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d --build

Open http://localhost:3000, log in as `admin` and open **Dashboards**. In Codespaces, open port 3000 from the **Ports** tab. To create errors:

    for i in $(seq 200); do curl -s http://localhost:8080/error >/dev/null; sleep 1; done

Alert thresholds, log labels and container privileges: [docs/observability.md](docs/observability.md).

### Application
![Application dashboard](docs/application.jpeg)
### Host
![Host dashboard](docs/host.jpeg)
### Containers
![Containers dashboard](docs/containers.jpeg)

The Containers dashboard showed Grafana near its 512 MB limit, so I raised it to 1 GB.

### An error spike appears: how to find the cause
1. On the Application dashboard, find when the error ratio rose and zoom to that time.
2. Use "Errors by path" to find the failing route.
3. Query Loki: `{service="app", level="ERROR"}` and read the exception.
4. Compare the `version` field with recent deploys.
5. Check the Host and Containers dashboards for resource pressure.

## Tests
    python3 -m venv .venv && . .venv/bin/activate
    pip install -r requirements-dev.txt
    ruff check . && pytest --cov=app

## Health script, Terraform and Kubernetes
- Health script, systemd timer and cron: [scripts/README.md](scripts/README.md)
- Terraform and AWS deploy: [infra/README.md](infra/README.md)
- Kubernetes deploy and EKS notes: [k8s/README.md](k8s/README.md)

## CI/CD configuration
Publishing to GHCR uses the built-in `GITHUB_TOKEN`. Deployment uses the repository
variables `AWS_DEPLOY_ROLE_ARN`, `AWS_REGION` and `EC2_INSTANCE_ID`; the deploy job is
skipped while the role ARN is empty.

Evidence of a successful image publish run (no AWS deploy):

![Release workflow run](docs/release-run.jpeg)

## Image size
103MB (python:3.13 Alpine, multi-stage build).

## Design decisions
- **Alpine over distroless:** keeps a shell for debugging and a simple Python setup, at the
  cost of a larger attack surface.
- **EC2 over ECS or EKS:** cheapest and simplest for one container, but there is no
  multi-host availability.
- **SSM over SSH:** no open port 22 and no keys to manage.
- **GHCR over ECR:** works without AWS and with the built-in token, but the package must be public.
- **Tags:** each release gets the commit SHA and `0.1.<run number>`; deploys use the SHA.
  This is an automatic build version, not true semantic release management.
- **Log labels:** only low-cardinality `service`, `container` and `level`; `path` and
  `status` are structured metadata.

## Deployment and rollback
A pull request runs lint, tests and a Trivy scan. A merge to `main` scans again, publishes the
image and, when configured, deploys it through SSM. `deploy.sh` checks `/health` and restarts
the previous image if the check fails. The container is replaced in place, so a deploy has a
short downtime. Zero-downtime updates are shown on Kubernetes only.

Manual rollback on EC2, using an earlier good SHA:

    aws ssm send-command --instance-ids INSTANCE_ID --document-name AWS-RunShellScript \
      --parameters "commands=['/usr/local/bin/deploy.sh ghcr.io/OWNER/devops-task:SHA']"

The pipeline targets one environment at a time, set by the repository variables. There is no
automatic staging-to-production promotion.

## Security considerations
- **Secrets:** none are committed; `.env` and `k8s/secret.env` are git-ignored.
- **Scanning:** Trivy fails the pipeline on CRITICAL findings.
- **IAM:** GitHub uses OIDC, limited to `main`. The instance can write to its log group and
  has the AWS-managed SSM core policy. Anyone who can push to `main` can change what runs.
- **Network:** EC2 exposes only 8080 (open to `0.0.0.0/0` by default; narrow `allowed_cidr`).
  The app serves plain HTTP and `/metrics` is public on that port.
- **Containers:** non-root app. Alloy and cAdvisor have host-level access, explained in the
  observability notes.

## Estimated monthly AWS cost (ap-south-1)
Approximate, on-demand, 730 hours, low traffic, before tax and free-tier credits.

| Item | Current design | With redundancy |
|---|---|---|
| t3.micro | $8 (1) | $16 (2) |
| Public IPv4 | $4 (1) | $15 (2 instances, 2 for the load balancer) |
| 10 GB gp3 disks | $1 | $2 |
| Application Load Balancer | none | about $20 |
| Logs and state storage | about $1 | about $3 |
| **Total** | **about $14** | **about $56** |

The redundant setup is not implemented.

## What I would improve with more time
- Apply the Terraform and record deploy and rollback evidence.
- A load balancer with HTTPS, two instances and no-downtime deploys.
- Promotion from staging to production with manual approval.
- `terraform validate` and plan checks in CI.
- Alertmanager routing, image signing and an SBOM.

## Use of AI tools
I used Claude (Anthropic) to generate and revise code, configuration and documentation,
including this README.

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