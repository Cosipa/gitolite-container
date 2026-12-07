#!/usr/bin/env bash
set -euo pipefail

REGISTRY="${REGISTRY:-registry.cosipa.dev}"
IMAGE="${IMAGE:-gitolite}"
TAG="${1:-latest}"
LOCAL_IMAGE="${IMAGE}:${TAG}"
REMOTE_IMAGE="${REGISTRY}/${LOCAL_IMAGE}"
BUILD_CONTEXT="$(dirname -- "${BASH_SOURCE[0]}")"

echo "Building ${LOCAL_IMAGE}..."
docker build --pull --no-cache --tag "${LOCAL_IMAGE}" "${BUILD_CONTEXT}"

echo "Tagging ${REMOTE_IMAGE}..."
docker tag "${LOCAL_IMAGE}" "${REMOTE_IMAGE}"

echo "Pushing ${REMOTE_IMAGE}..."
docker push "${REMOTE_IMAGE}"

echo "Done: ${REMOTE_IMAGE}"
