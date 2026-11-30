#!/usr/bin/env bash
set -euo pipefail

image=${1:?Usage: deploy-ecs.sh IMAGE}
: "${ECS_CLUSTER:?Set ECS_CLUSTER}"
: "${ECS_SERVICE:?Set ECS_SERVICE}"
container=${ECS_CONTAINER:-release-api}

service=$(aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE")
previous=$(jq -er '.services[0].taskDefinition' <<<"$service")
jq -e '.services[0] | .deploymentController.type == "ECS" and
    .deploymentConfiguration.deploymentCircuitBreaker.enable and
    .deploymentConfiguration.deploymentCircuitBreaker.rollback' <<<"$service" >/dev/null

task=$(aws ecs describe-task-definition --task-definition "$previous" --query taskDefinition)
definition=$(jq -e --arg name "$container" --arg image "$image" '
    if ([.containerDefinitions[] | select(.name == $name)] | length) != 1 then
        error("Expected one matching container")
    else
        del(.taskDefinitionArn, .revision, .status, .requiresAttributes,
            .compatibilities, .registeredAt, .registeredBy, .deregisteredAt, .deleteRequestedAt)
        | (.containerDefinitions[] | select(.name == $name) | .image) = $image
    end' <<<"$task")
revision=$(aws ecs register-task-definition --cli-input-json "$definition" \
    --query taskDefinition.taskDefinitionArn --output text)
aws ecs update-service --cluster "$ECS_CLUSTER" --service "$ECS_SERVICE" \
    --task-definition "$revision" >/dev/null
aws ecs wait services-stable --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE"
active=$(aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" \
    --query 'services[0].taskDefinition' --output text)
if [[ "$active" != "$revision" ]]; then
    echo "ECS did not converge to $revision. Active revision: $active" >&2
    exit 1
fi
echo "ECS deployment stable on $revision"
