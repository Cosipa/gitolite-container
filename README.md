# Gitolite on Kubernetes

A Kubernetes-focused fork of
[miracle2k/docker-gitolite](https://github.com/miracle2k/docker-gitolite). The
container runs Gitolite v3.6.15 and OpenSSH as the non-root `git` user (UID
`106`, GID `107`) on TCP port `2222`.

## Kubernetes deployment

1. For a new installation, set `ADMIN_PUB_SSH_KEY` in `gitolite-configmap.yaml`
   to the full line from your admin SSH **public** key. If the repository volume
   already has `gitolite-admin.git`, Gitolite uses the saved access rules
   instead.

Clone the admin repository using
`git clone ssh://git@<host>:2222/gitolite-admin`, replacing `<host>` with the
Service address or `localhost` for port forwarding.

### Persistent data and upgrades

- `/home/git/repositories` holds all repositories, including
  `gitolite-admin.git`. On a fresh container, Gitolite reconstructs its access
  rules from that repo when it already exists.
- `/etc/ssh` holds the generated server host keys. Preserve both PVCs. Replacing
  the host-key PVC without restoring the keys changes the server identity
  clients see. The image's `sshd_config` lives outside this volume.
- The process does not recursively change volume ownership. Verify UID `106` /
  GID `107` can write the mounted directories and read any restored host keys.
  If migrating from upstream's repository-hosted `.ssh/host-keys`, restore those
  keys into `/etc/ssh` to preserve the server identity; this fork does not
  import them automatically.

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

## Publish an image

The [GHCR workflow](.github/workflows/publish.yml) runs after image-related
changes on the default branch, on demand, and from the
[weekly refresh](.github/workflows/scheduled-publish.yml) on Mondays at 04:23
UTC. It pulls the current Debian base and builds against live APT repositories.
If the base digest, image source files, and installed package versions match the
rolling image, it skips publication. Changed builds must pass the SSH test
before publication. Source revision and base digest are recorded in the image
labels; the package versions can be read from its `dpkg` database.

Images are published to `ghcr.io/<owner>/<repo>` using `GITHUB_TOKEN`. There is
no `latest` tag or matching Git release tag:

- `3.6.15` moves to the newest build of Gitolite 3.6.15.
- `3.6.15-2026-08-24` is a dated build (UTC). A second distinct build that day
  gets `.2`, then `.3`, and so on. The workflow does not overwrite dated tags.

After the first successful publish, set the GHCR package visibility to
**Public** in GitHub's package settings if you want anonymous pulls. A public
source repo does not make the package public automatically.

GitHub can disable public-repo schedules after 60 days without repository
activity. For an unattended timer independent of that cutoff, dispatch
`publish.yml` on the default branch via GitHub's workflow dispatch API
(`POST /repos/{owner}/{repo}/actions/workflows/publish.yml/dispatch`). The
weekly schedule lives in a separate workflow so the publisher itself can still
be dispatched.

With Renovate enabled for this repo, [`renovate.json`](renovate.json) tracks
Gitolite release tags and proposes updating `GITOLITE_VERSION` and
`GITOLITE_COMMIT` together. The weekly refresh only updates what ships with the
selected Gitolite version; it does not change the pinned Gitolite release.

## Differences from upstream

- Ubuntu was replaced with Debian Trixie Slim; Gitolite is still pinned to
  v3.6.15.
- `ADMIN_PUB_SSH_KEY` replaces `SSH_KEY`. The old `GIT_CONFIG_KEYS`,
  `LOCAL_CODE`, and `TRUST_HOSTS` environment variables and automatic mirroring
  key setup are no longer supported. Use `gitolite.rc` for Gitolite
  configuration.
- OpenSSH uses `StrictModes yes` and no longer opts in to legacy `ssh-rsa`
  (SHA-1) signatures. RSA keys still work with clients that support RSA/SHA-2.
