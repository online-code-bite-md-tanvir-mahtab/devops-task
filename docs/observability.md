# Observability

    cp .env.example .env    # then set your own password
    docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d --build

Grafana: http://localhost:3000 (user `admin`).

## Log labels
`service`, `container` and `level` are labels because they have few values.
`path` and `status` are structured metadata: filterable without creating new streams.

## Alert thresholds
| Alert | Condition | Reasoning |
|---|---|---|
| AppDown | down 1m | 4 missed scrapes, so one blip does not page |
| HighErrorRate | 5xx over 5% for 2m | above normal noise, still fast to detect |
| HostDiskHigh | over 80% for 10m | disks fill slowly; leaves time to act |
| ContainerMemoryHigh | over 85% of limit for 5m | warns before the OOM kill, ignores short peaks |

## Privileges
- Alloy: root and the Docker socket, to discover containers and read logs. `:ro` does not restrict the Docker API, so treat this as root on the host.
- cAdvisor: privileged, `/dev/kmsg` and read-only host mounts, to read cgroups and OOM events.
- Node Exporter: host network and PID namespace, read-only `/`, to measure the host.

## Investigating an error spike
1. On the Application dashboard, note when the error ratio rose.
2. Check "Errors by path" to find the failing route.
3. Zoom to that time and filter the logs: `{service="app", level="ERROR"} | path="/error"`.
4. Read the exception in the "unhandled error" entry and compare the `version` field with recent deploys.
5. Check the Containers and Host dashboards for CPU, memory or disk pressure at the same time.
