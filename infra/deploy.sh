#!/usr/bin/env bash
# Usage: deploy.sh IMAGE. Runs on the EC2 host; rolls back if /health fails.
set -euo pipefail
new=${1:?image required}
# shellcheck source=/dev/null
source /etc/devops-task.env

run() {
  docker rm -f app >/dev/null 2>&1 || true
  docker run -d --name app --restart unless-stopped -p 8080:8080 \
    --read-only --cap-drop ALL --security-opt no-new-privileges \
    --memory 256m -e ENVIRONMENT="$ENVIRONMENT" \
    --log-driver awslogs --log-opt awslogs-region="$AWS_REGION" \
    --log-opt awslogs-group="$LOG_GROUP" "$1"
}

healthy() {
  for _ in $(seq 1 20); do
    curl -fsS -m 2 http://127.0.0.1:8080/health && return 0
    sleep 3
  done
  return 1
}

previous=$(docker inspect app --format '{{.Config.Image}}' 2>/dev/null || true)
docker pull "$new"
if run "$new" && healthy; then
  echo "deployed $new"
  exit 0
fi
echo "smoke test failed for $new" >&2
if [[ -n $previous ]]; then
  run "$previous"
  healthy && echo "rolled back to $previous" >&2
fi
exit 1
