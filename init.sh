#!/bin/sh

set -e

# Require a set admin public key or the gitolite-admin repo to be able to start.
if [ -z "${ADMIN_PUB_SSH_KEY:-}" ] && [ ! -d /home/git/repositories/gitolite-admin.git ]; then
  echo "First startup detected: Set ADMIN_PUB_SSH_KEY to your admin public key." >&2
  exit 1
fi

# Generate a host key if we don't have one.
if [ ! -e /etc/ssh/ssh_host_rsa_key ]; then
  echo "Generating missing SSH host keys..."
  ssh-keygen -A
fi

# Create git user's ssh folder
cd /home/git
mkdir -p ./.ssh
chmod 700 ./.ssh

if [ ! -d ./.gitolite ]; then
  if [ ! -w ./repositories ]; then
    echo "Cannot write to /home/git/repositories as git. Check volume permissions." >&2
    exit 1
  fi

  # Bootstrap gitolite if there's no gitolite-admin repo.
  if [ ! -d ./repositories/gitolite-admin.git ]; then
    echo "Initializing gitolite, admin public key will have privileges on admin repo"
    printf '%s\n' "$ADMIN_PUB_SSH_KEY" > /tmp/admin.pub
    bin/gitolite setup -pk /tmp/admin.pub
    rm /tmp/admin.pub
  else
    # Rebuild from the existing gitolite-admin repo without committing to it.
    mkdir -p .gitolite/logs
    if [ ! -f .gitolite.rc ]; then
      bin/gitolite print-default-rc > .gitolite.rc
    fi

    # Set up hooks for the following post-update hook call.
    bin/gitolite setup --hooks-only

    # Update authorized_keys based on the gitolite-admin repo by triggering
    # its post-update hook. Use its configured HEAD.
    admin_repo=/home/git/repositories/gitolite-admin.git
    admin_head=$(git -C "$admin_repo" symbolic-ref HEAD)
    # The hook runs Git commands relative to its bare admin repository.
    (
      cd "$admin_repo"
      GL_LIBDIR="$(/home/git/bin/gitolite query-rc GL_LIBDIR)" PATH="$PATH:/home/git/bin" \
        hooks/post-update "$admin_head"
    )
  fi
else
  # Resync on every restart.
  bin/gitolite setup
fi

echo "Executing $*"
exec "$@"
