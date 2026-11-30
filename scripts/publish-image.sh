#!/usr/bin/env bash
set -euo pipefail
: "${IMAGE:?Set IMAGE to the registry URI with a commit tag}"
target=${1:?Usage: publish-image.sh ghcr|ecs}
registry=${IMAGE%%/*}
docker build --label "org.opencontainers.image.revision=${REVISION:-unknown}" -t "$IMAGE" .
(
    export DOCKER_CONFIG
    DOCKER_CONFIG=$(mktemp -d)
    trap 'rm -rf -- "$DOCKER_CONFIG"' EXIT
    case "$target" in
        ghcr)
            [[ "$registry" == ghcr.io ]]
            printf '%s' "$GHCR_TOKEN" | docker login "$registry" -u "$GHCR_USER" --password-stdin
            ;;
        ecs)
            : "${AWS_DEFAULT_REGION:?Set AWS_DEFAULT_REGION}"
            [[ "$registry" =~ ^[0-9]{12}\.dkr\.ecr\.[a-z0-9-]+\.amazonaws\.com$ ]]
            aws ecr get-login-password --region "$AWS_DEFAULT_REGION" |
                docker login "$registry" -u AWS --password-stdin
            ;;
        *)
            echo "Unknown registry target: $target" >&2
            exit 2
            ;;
    esac
    docker push "$IMAGE"
)
