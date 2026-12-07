#!/usr/bin/env bash
set -euo pipefail

image="ghcr.io/${GITHUB_REPOSITORY,,}"
version=$(sed -nE 's/^ARG GITOLITE_VERSION=v([0-9]+\.[0-9]+\.[0-9]+)$/\1/p' Dockerfile)
base=$(sed -nE 's/^ARG BASE_IMAGE=([^[:space:]]+)$/\1/p' Dockerfile)
if [[ -z "$version" || -z "$base" ]]; then
  echo 'Could not read the Gitolite release or Debian base from Dockerfile.' >&2
  exit 1
fi

rolling="$image:$version"
candidate=docker-gitolite:publish

# Compare inputs and package versions, not the image ID, which can differ on
# otherwise equivalent builds due to timestamps and other image metadata.
image_fingerprint() {
  local ref=$1
  docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.base.digest"}} {{index .Config.Labels "io.github.docker-gitolite.build-inputs"}}' "$ref" || return
  # dpkg-query expands these fields
  # shellcheck disable=SC2016
  docker run --rm --network none --entrypoint dpkg-query "$ref" \
    -W -f='${binary:Package}\t${Version}\n' | LC_ALL=C sort
}

remote_tag_exists() {
  local output
  if output=$(docker buildx imagetools inspect "$1" 2>&1); then
    return 0
  fi
  case "$output" in
    *': not found'|*'manifest unknown'*) return 1 ;;
    *) printf 'Could not inspect %s: %s\n' "$1" "$output" >&2; exit 1 ;;
  esac
}

# Pull the current stable Debian tag, then build against exactly what we pulled.
docker pull "$base"
base_ref=$(docker image inspect --format '{{index .RepoDigests 0}}' "$base")
# Publish a numeric date tag once even if the old-format build is otherwise identical.
inputs=$({ printf 'release-tag-format=version.utcdate\n'; git ls-tree HEAD -- Dockerfile .dockerignore init.sh sshd_config; } | sha256sum | cut -d ' ' -f 1)
docker build --pull --no-cache \
  --build-arg "BASE_IMAGE=$base_ref" \
  --label "org.opencontainers.image.source=$GITHUB_SERVER_URL/$GITHUB_REPOSITORY" \
  --label "org.opencontainers.image.revision=$(git rev-parse HEAD)" \
  --label "org.opencontainers.image.version=$version" \
  --label "org.opencontainers.image.base.name=$base" \
  --label "org.opencontainers.image.base.digest=${base_ref##*@}" \
  --label "io.github.docker-gitolite.build-inputs=$inputs" \
  --tag "$candidate" .
candidate_fingerprint=$(image_fingerprint "$candidate")

printf '%s' "$GHCR_TOKEN" | docker login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
unset GHCR_TOKEN
if remote_tag_exists "$rolling"; then
  docker pull "$rolling"
  published_fingerprint=$(image_fingerprint "$rolling")
  if [[ "$candidate_fingerprint" == "$published_fingerprint" ]]; then
    printf 'No build input or package changes for %s; nothing to publish.\n' "$rolling"
    exit 0
  fi
fi

# Reuse the dated image if a previous run pushed it but did not move the alias.
dated="$image:$version.$(date -u +%Y%m%d)"
publish_ref="$candidate"
if remote_tag_exists "$dated"; then
  docker pull "$dated"
  published_fingerprint=$(image_fingerprint "$dated")
  if [[ "$candidate_fingerprint" != "$published_fingerprint" ]]; then
    printf '%s already points to a different build; retry on the next UTC day.\n' "$dated" >&2
    exit 1
  fi
  publish_ref="$dated"
fi

# Test the exact image being published before changing either remote tag.
bash test/integration.sh "$publish_ref"
if [[ "$publish_ref" == "$candidate" ]]; then
  docker tag "$candidate" "$dated"
  docker push "$dated"
fi

# Publish the exact dated manifest under the rolling tag.
docker buildx imagetools create --prefer-index=false --tag "$rolling" "$dated"
printf 'Published %s as %s\n' "$dated" "$rolling"
