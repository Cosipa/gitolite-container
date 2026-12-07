#!/usr/bin/env bash

set -euo pipefail

image="${1:-ghcr.io/cosipa/gitolite-container:3.6.15}"
workdir="$(mktemp -d)"
container_id=""
last_ssh_output=""

# Invoked indirectly by the EXIT trap below.
# shellcheck disable=SC2317,SC2329
cleanup() {
  local status=$?

  if [[ -n "$container_id" ]]; then
    if (( status != 0 )); then
      docker inspect --format 'container state: {{.State.Status}} (exit {{.State.ExitCode}}): {{.State.Error}}' "$container_id" >&2 || true
      docker logs "$container_id" >&2 || true
    fi
    docker rm -fv "$container_id" >/dev/null 2>&1 || true
  fi
  rm -rf "$workdir"
  exit "$status"
}
trap cleanup EXIT

ssh-keygen -q -t ed25519 -N '' -f "$workdir/admin-key"
container_id="$(docker run --detach \
  --publish 127.0.0.1::2222 \
  --env ADMIN_PUB_SSH_KEY="$(<"$workdir/admin-key.pub")" \
  "$image")"

for _ in {1..30}; do
  port="$(docker port "$container_id" 2222/tcp | awk -F: 'NR == 1 { print $NF }')"
  if [[ -n "$port" ]]; then
    # The bootstrap key should be able to see the admin repository.
    if output="$(ssh \
      -i "$workdir/admin-key" \
      -o BatchMode=yes \
      -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null \
      -p "$port" \
      git@127.0.0.1 info 2>&1)" &&
      grep -Eq '[[:blank:]]gitolite-admin$' <<<"$output"; then
      printf '%s\n' "$output"
      exit 0
    fi
  fi
  last_ssh_output="${output:-}"
  sleep 1
done

echo "Gitolite SSH check failed: expected to see gitolite-admin" >&2
printf 'Last SSH attempt:\n%s\n' "${last_ssh_output:-no connection attempt}" >&2
exit 1
