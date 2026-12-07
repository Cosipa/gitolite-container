### gitolite on docker

Runs a SSH server, serving gitolite as the `git` user. Non-root, that is, sshd
itself runs as `git`.

On the first start, it will run `gitolite setup` with a starting ssh key you
provided, or you can bootstrap with an existing gitolite-admin repository.

On subsequent starts, will run "gitolite setup" everytime to integrate any
outside changes.

### Changelog

- 2026-08-23: Upgrade to Gitolite v3.6.15 and Ubuntu 26.04 LTS; pin the base
  image, Gitolite commit, and Ubuntu package snapshot.
- 2020-09-30: `sshd` no longer runs as `root`, but now runs as the `git` user.

### Build and update policy

The image uses `debian:trixie-slim` and Debian's normal APT repositories so
clean builds pick up security updates. Gitolite v3.6.15 is still fetched by tag
and verified against its pinned commit.

[`.github/workflows/build.yml`](.github/workflows/build.yml) builds from scratch
and exercises SSH on pushes, pull requests, manual runs, and daily. It only
tests the image; it does not publish or deploy it. To test locally:

    docker build --pull --no-cache --tag docker-gitolite:test .
    bash test/integration.sh docker-gitolite:test

This first pass retains upstream's startup and volume behavior. It does not
include the planned single-PVC layout or `StrictModes yes`; test it locally
rather than exposing it publicly.

### Publishing a release

Run [`.github/workflows/release.yml`](.github/workflows/release.yml) manually
from `master` to build, test, and publish an explicit release. Set the
repository variables `DOCKERHUB_USERNAME` and `DOCKERHUB_IMAGE` (such as
`myuser/gitolite`), and store a Docker Hub write token in the `DOCKERHUB_TOKEN`
secret. The workflow publishes `latest` and an immutable release tag, with a
matching annotated Git tag:

    v<gitolite-version>-debian-<debian-suite>-<YYYYMMDD>.<sequence>

### Examples

New installation:

    docker run -p 127.0.0.1:2222:2222 -e ADMIN_PUB_SSH_KEY="$(cat ~/.ssh/id_rsa.pub)" docker-gitolite:test

Use an existing gitolite installation:

    docker run -p 127.0.0.1:2222:2222 -v /var/vcroot/git:/home/git/repositories docker-gitolite:test

### Environment variables:

**ADMIN_PUB_SSH_KEY**

Admin SSH public key for first setup. If `gitolite-admin` already exists, this
variable is ignored and the saved access rules are used.

**GIT_CONFIG_KEYS** **LOCAL_CODE** (example value: _$ENV{HOME}/local_)

These will be inserted into gitolite.rc.

**TRUST_HOSTS**

Hostnames (only a single one is supported currently) to add to known_hosts, i.e.
_github.com_.

### Directories you could bind mount (or use --volumes-from)

`/home/git/repositories` - The actual git repositories will be stored here.

`/etc/ssh` - The SSH host keys are stored here; they are generated when the
container starts, and if you don't maintain them across containers, your clients
will see warnings that they changed. The image's managed `sshd_config` lives
outside this volume, so an existing host-key volume cannot retain a stale server
configuration.

### SSH host key

The container needs a host key that is personal to your installation. This host
key authenticates the server to clients.

The first time the container starts, a host key will be generated. This won't
work well if your container is recreated often; because when the host key
changes, your git clients will show warnings and refuse to work.

To fix this, you have a couple of options:

1. You can make `/etc/ssh` a volume; the host key is stored there.

2. You can make sure a directory `/home/git/repositories/.ssh/host-keys` exists
   and contains the host keys. If that is the case, they will be used. You may
   want to prefer this over (1) because you only need a single volume.

3. TODO: Allow specifying the host keys via an env var.

### Mirroring

If your gitolite install needs to mirror (that is, execute git push itself), the
image can help you:

- The git user will have a ssh key generated for itself. Access the public key
  using `docker cp CID:/home/git/.ssh/id_rsa.pub .`.

  Note that if you keep recreating the container, rather than restarting, a new
  key will be generated. To prevent this, you can mount the `/home/git/.ssh`
  directory. Alternatively, if the folder `/home/git/repositories/.ssh/client`
  exists, the files in that folder will be used (copied to `/home/git/.ssh`).
  You may want to prefer this over a separate volume for the ssh files.

- Use the `TRUST_HOSTS` environment variable to prepare the `.ssh/known_hosts`
  file. If given, `known_hosts` will be completely overridden on container
  start.

### Further customization

If you need to use things like custom hooks, you have different options:

- Point the _LOCAL_CODE_ variable to something like
  "$ENV{HOME}/.gitolite/local", use the gitolite-admin repo to provide the data.
- You could bind mount files into the container (xxx: how to provide certain
  files (gitolite.rc) before setup runs?)
- Derive a custom Docker image, ADD the files (xxx: how to provide certain files
  (gitolite.rc) before setup runs?)
- Manually interact with a container, but lose it disposible nature.
