#!/usr/bin/env bash
set -euo pipefail

image=${1:?Usage: deploy-local.sh IMAGE [true|false]}
simulate_unhealthy=${2:-false}
port=${STAGING_PORT:-8081}
service=release-api-staging
backup=${service}-previous
url="http://127.0.0.1:${port}/health"

wait_for_health() {
    for ((attempt = 1; attempt <= 20; attempt++)); do
        if [[ "$(curl -s --max-time 2 -o /dev/null -w '%{http_code}' "$url")" == 200 ]]; then
            return 0
        fi
        sleep 1
    done
    return 1
}

if docker container inspect "$backup" >/dev/null 2>&1; then
    echo "Found a retained rollback container. Resolve it before another deployment." >&2
    exit 1
fi

has_previous=false
if docker container inspect "$service" >/dev/null 2>&1; then
    wait_for_health
    docker rename "$service" "$backup"
    if ! docker stop "$backup"; then
        docker rename "$backup" "$service"
        exit 1
    fi
    has_previous=true
fi

if docker run -d --name "$service" -p "127.0.0.1:${port}:8080" \
    -e "SIMULATE_UNHEALTHY=$simulate_unhealthy" "$image" && wait_for_health; then
    if "$has_previous"; then
        docker rm "$backup"
    fi
    echo "Deployment healthy at $url"
    exit 0
fi

docker logs --tail 50 "$service" || true
if docker container inspect "$service" >/dev/null 2>&1; then
    docker rm -f "$service"
fi
if "$has_previous"; then
    docker rename "$backup" "$service"
    docker start "$service"
    wait_for_health
    echo "Rollback verified at $url" >&2
fi
exit 1
