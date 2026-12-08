# Gitolite docker image

[![Weekly image refresh](https://github.com/Cosipa/gitolite-container/actions/workflows/scheduled-publish.yml/badge.svg)](https://github.com/Cosipa/gitolite-container/actions/workflows/scheduled-publish.yml)

A Kubernetes-focused fork of
[miracle2k/docker-gitolite](https://github.com/miracle2k/docker-gitolite). With
public image publishing and updated base image focused on security.

The container runs a pinned Gitolite version and OpenSSH as the non-root `git`
user (UID `106`, GID `107`) on TCP port `2222`.

- Ubuntu was replaced with Debian Trixie Slim. Updates and image publishing is
  handled differently, github actions updates the container image when the base
  debian changes, and renovate will notify when a gitolite version is released,
  bootstrap behaviour has been modified to be more solid and minimal.

> I intend to maintain this image with a security posture that is good enough
> for my use case, more on software updates below.

## Kubernetes deployment

For a new installation, paste your `ADMIN_PUB_SSH_KEY` (self explanatory) in
`kubernetes/gitolite-configmap.yaml`.

If you are bootstrapping from a migrated setup, with an existing gitolite repos
folder, including the `gitolite-admin.git`:

- Gitolite uses the saved access rules instead, ignoring the env variable above,
  you may delete the gitolite-bootstrap configmap if you so choose after first
  install.

To start using and configuring gitolite: clone the admin repository using
`git clone ssh://git@<host>:2222/gitolite-admin`, replacing `<host>` with the
Service address, and port you may also want to change in the service.

### Persistent data and upgrades

- `/home/git/repositories` holds all repositories, including
  `gitolite-admin.git`.

- `/etc/ssh` holds the generated server host keys. Replacing this host-key PVC
  changes the server identity clients see (host key mismatch errors). The
  image's `sshd_config` is not persisted here.

- UID `106` / GID `107` must be able to write to the mounted directories.
  Instead of doing `chmod` at the container level, like it is common in many
  docker images, we rely on the fsGroup settings on the deployment spec to make
  sure the filesystem's permissions are correct (tested with longhorn).

## Build and test locally

```sh
docker build --pull --no-cache -t docker-gitolite:test .
bash test/integration.sh docker-gitolite:test
```

Clean builds use current Debian Trixie packages and verify Gitolite's release
against its pinned commit. [CI](.github/workflows/build.yml) lints the scripts
and builds and tests the image on pull requests and manual runs. The publish
workflow separately tests the image it will push.

To try the image with Docker using named volumes:

```sh
docker run --rm -p 127.0.0.1:2222:2222 \
  -e ADMIN_PUB_SSH_KEY="$(cat ~/.ssh/id_ed25519.pub)" \
  -v gitolite-repositories:/home/git/repositories \
  -v gitolite-host-keys:/etc/ssh \
  docker-gitolite:test
```

## Image publishing and maintenance

The [GHCR workflow](.github/workflows/publish.yml) runs after image-related
changes on the default branch, on demand, and from the
[weekly refresh](.github/workflows/scheduled-publish.yml) on Mondays at 04:23
UTC.

It pulls the current Debian base and builds against live APT repositories. If
the base digest, image source files, and installed package versions match the
rolling image, no new image is published. Source revision and base digest are
included in the image labels.

- `3.6.15` corresponds to that gitolite build, and `3.6.15.20261207` has an
  immutable build tag, indicating the last debian base refresh date.

- You may use a tool like Renovate paired with the inmutable dated tag.

Renovate is enabled for this repo, [`renovate.json`](renovate.json) tracks
Gitolite release tags and will open a PR for updating `GITOLITE_VERSION` and
`GITOLITE_COMMIT` together, there's also an integration test in
[`test/integration.sh`](test/integration.sh) that runs on CI, testing every
image before it goes public.

The weekly refresh only updates what ships with the selected Gitolite version
(debian and its packages).

Gitolite version updates are notified by renovate, but applied manually. If you
have any issues or recommendations, feel free to open an issue/PR or write me an
email.
