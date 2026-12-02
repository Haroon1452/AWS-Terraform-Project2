#!/bin/bash
set -Eeuo pipefail
umask 077

# ==========================================
# AWS CI/CD Project 2 - Deployment Script
# ==========================================

AWS_REGION="eu-north-1"
AWS_ACCOUNT_ID="294488969775"
ECR_REPOSITORY="aws-cicd-app"

ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

CONTAINER_NAME="aws-cicd-app"
BACKUP_CONTAINER="${CONTAINER_NAME}-backup"

APP_PORT="3000"
HEALTH_URL="http://127.0.0.1:${APP_PORT}/health"

DEPLOY_DIR="/opt/aws-cicd-app"
LOCK_FILE="${DEPLOY_DIR}/deployment.lock"
STATE_FILE="${DEPLOY_DIR}/deployment-state.txt"

IMAGE_TAG="${1:-}"

DOCKER_CONFIG_DIR=""
STATE_TMP=""
PREVIOUS_IMAGE=""
PREVIOUS_IMAGE_ID=""
ORIGINAL_CONTAINER_ID=""
DEPLOYMENT_STARTED=false

# ------------------------------------------
# Logging
# ------------------------------------------

log() {
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] $*"
}

# ------------------------------------------
# Validate execution privileges and input
# ------------------------------------------

if [[ "${EUID}" -ne 0 ]]; then
    log "ERROR: Run this script as root."
    exit 1
fi

if [[ "$#" -ne 1 ]] ||
   [[ ! "${IMAGE_TAG}" =~ ^[a-f0-9]{40}$ ]]; then
    log "ERROR: Exactly one valid Git commit SHA is required."
    exit 1
fi

IMAGE_URI="${ECR_REGISTRY}/${ECR_REPOSITORY}:${IMAGE_TAG}"

# ------------------------------------------
# Prevent concurrent deployments
# ------------------------------------------

mkdir -p "${DEPLOY_DIR}"

exec 9>"${LOCK_FILE}"

if ! flock -n 9; then
    log "ERROR: Another deployment is already running."
    exit 1
fi

# ------------------------------------------
# Temporary file and credential cleanup
# ------------------------------------------

# Invoked indirectly by the EXIT trap.
# shellcheck disable=SC2329

cleanup() {
    if [[ -n "${DOCKER_CONFIG_DIR}" ]]; then
        rm -rf -- "${DOCKER_CONFIG_DIR}" ||
            log "WARNING: Docker credential cleanup failed."
    fi

    if [[ -n "${STATE_TMP}" ]]; then
        rm -f -- "${STATE_TMP}" ||
            log "WARNING: Temporary state cleanup failed."
    fi
}

trap cleanup EXIT

# ------------------------------------------
# Application health check
# ------------------------------------------

health_check() {
    local attempt
    local http_code
    local running

    for attempt in $(seq 1 12); do

        running=$(docker inspect \
            --format '{{.State.Running}}' \
            "${CONTAINER_NAME}" 2>/dev/null) || running="false"

        http_code=$(curl \
            --silent \
            --connect-timeout 2 \
            --max-time 5 \
            --output /dev/null \
            --write-out '%{http_code}' \
            "${HEALTH_URL}") || http_code="000"

        if [[ "${running}" == "true" &&
              "${http_code}" == "200" ]]; then

            log "Application health check passed."
            return 0
        fi

        log "Health check attempt ${attempt}/12 failed."
        sleep 5
    done

    return 1
}

# ------------------------------------------
# Atomic deployment state update
# ------------------------------------------

write_state() {
    local current_uri="$1"
    local current_id="$2"
    local previous_uri="$3"
    local previous_id="$4"

    STATE_TMP=$(mktemp "${DEPLOY_DIR}/.state.XXXXXX") ||
        return 1

    {
        printf 'current_image=%s\n' "${current_uri}"
        printf 'current_image_id=%s\n' "${current_id}"
        printf 'previous_image=%s\n' "${previous_uri}"
        printf 'previous_image_id=%s\n' "${previous_id}"
        printf 'updated_at=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    } > "${STATE_TMP}" || return 1

    mv -f -- "${STATE_TMP}" "${STATE_FILE}" || return 1

    STATE_TMP=""
}

# ------------------------------------------
# Start application container
# ------------------------------------------

start_container() {
    local image="$1"

    docker run -d \
        --name "${CONTAINER_NAME}" \
        --restart unless-stopped \
        -p "${APP_PORT}:${APP_PORT}" \
        "${image}"
}

# ------------------------------------------
# Automatic rollback
# ------------------------------------------

rollback() {
    local active_id

    log "Starting automatic rollback."

    if docker container inspect \
        "${BACKUP_CONTAINER}" >/dev/null 2>&1; then

        if docker container inspect \
            "${CONTAINER_NAME}" >/dev/null 2>&1; then

            active_id=$(docker inspect \
                --format '{{.Id}}' \
                "${CONTAINER_NAME}") || return 1

            if [[ "${active_id}" == "${ORIGINAL_CONTAINER_ID}" ]]; then
                log "ERROR: Unexpected original container state."
                return 1
            fi

            docker rm -f "${CONTAINER_NAME}" || return 1
        fi

        docker rename \
            "${BACKUP_CONTAINER}" \
            "${CONTAINER_NAME}" || return 1

    else
        active_id=$(docker inspect \
            --format '{{.Id}}' \
            "${CONTAINER_NAME}") || return 1

        if [[ "${active_id}" != "${ORIGINAL_CONTAINER_ID}" ]]; then
            log "ERROR: Original container cannot be identified."
            return 1
        fi
    fi

    docker start "${CONTAINER_NAME}" || return 1

    if health_check; then
        log "Rollback completed successfully."
        return 0
    fi

    log "CRITICAL: Rollback health check failed."
    return 1
}

# ------------------------------------------
# Error handling
# ------------------------------------------

handle_error() {
    local exit_code="$1"

    trap - ERR INT TERM

    log "ERROR: Deployment failed with exit code ${exit_code}."

    if [[ "${DEPLOYMENT_STARTED}" == "true" ]]; then

        if rollback; then
            log "Previous working version restored."
        else
            log "CRITICAL: Manual recovery is required."
        fi

    else
        log "Existing application was not replaced."
    fi

    exit "${exit_code}"
}

trap 'handle_error $?' ERR
trap 'handle_error 130' INT
trap 'handle_error 143' TERM

# ------------------------------------------
# Verify Docker and existing application
# ------------------------------------------

log "Starting deployment: ${IMAGE_TAG}"

docker info >/dev/null

if docker container inspect \
    "${BACKUP_CONTAINER}" >/dev/null 2>&1; then

    log "ERROR: An existing backup container requires review."
    exit 1
fi

if ! docker container inspect \
    "${CONTAINER_NAME}" >/dev/null 2>&1; then

    log "ERROR: Existing application container not found."
    exit 1
fi

ORIGINAL_CONTAINER_ID=$(docker inspect \
    --format '{{.Id}}' \
    "${CONTAINER_NAME}")

PREVIOUS_IMAGE=$(docker inspect \
    --format '{{.Config.Image}}' \
    "${CONTAINER_NAME}")

PREVIOUS_IMAGE_ID=$(docker inspect \
    --format '{{.Image}}' \
    "${CONTAINER_NAME}")

log "Current application image: ${PREVIOUS_IMAGE}"
log "Current image ID: ${PREVIOUS_IMAGE_ID}"

if ! health_check; then
    log "ERROR: Existing application is unhealthy."
    exit 1
fi

# ------------------------------------------
# Authenticate using isolated credentials
# ------------------------------------------

DOCKER_CONFIG_DIR=$(mktemp -d \
    "${DEPLOY_DIR}/.docker-auth.XXXXXX")

log "Authenticating with Amazon ECR."

aws ecr get-login-password \
    --region "${AWS_REGION}" |
    docker --config "${DOCKER_CONFIG_DIR}" login \
        --username AWS \
        --password-stdin "${ECR_REGISTRY}"

# ------------------------------------------
# Pull new application image
# ------------------------------------------

log "Pulling new image: ${IMAGE_URI}"

docker --config "${DOCKER_CONFIG_DIR}" pull "${IMAGE_URI}"

docker --config "${DOCKER_CONFIG_DIR}" logout "${ECR_REGISTRY}"

rm -rf -- "${DOCKER_CONFIG_DIR}"
DOCKER_CONFIG_DIR=""

NEW_IMAGE_ID=$(docker image inspect \
    --format '{{.Id}}' \
    "${IMAGE_URI}")

# ------------------------------------------
# Avoid unnecessary redeployment
# ------------------------------------------

if [[ "${NEW_IMAGE_ID}" == "${PREVIOUS_IMAGE_ID}" ]]; then

    log "Requested image is already running."

    if [[ ! -f "${STATE_FILE}" ]]; then
        write_state \
            "${PREVIOUS_IMAGE}" \
            "${PREVIOUS_IMAGE_ID}" \
            "" \
            ""
    fi

    log "No container replacement required."
    exit 0
fi

# ------------------------------------------
# Preserve original container
# ------------------------------------------

DEPLOYMENT_STARTED=true

log "Stopping existing application."

docker stop --time 10 "${CONTAINER_NAME}"

log "Preserving original container."

docker rename \
    "${CONTAINER_NAME}" \
    "${BACKUP_CONTAINER}"

# ------------------------------------------
# Start new application
# ------------------------------------------

log "Starting new application container."

start_container "${IMAGE_URI}"

# ------------------------------------------
# Verify new application
# ------------------------------------------

if ! health_check; then
    log "ERROR: New application failed health checks."
    handle_error 1
fi

# ------------------------------------------
# Record successful deployment
# ------------------------------------------

write_state \
    "${IMAGE_URI}" \
    "${NEW_IMAGE_ID}" \
    "${PREVIOUS_IMAGE}" \
    "${PREVIOUS_IMAGE_ID}"

DEPLOYMENT_STARTED=false

# ------------------------------------------
# Remove old container after successful test
# ------------------------------------------

if ! docker rm "${BACKUP_CONTAINER}"; then
    log "WARNING: Backup container cleanup failed."
    log "Review backup container before next deployment."
fi

# Previous Docker image remains available locally.

log "Deployment completed successfully."
log "Current image: ${IMAGE_URI}"
log "Previous image: ${PREVIOUS_IMAGE}"

exit 0
