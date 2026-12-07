# syntax=docker/dockerfile:1
# Release builds resolve this floating tag to a digest for each build.
ARG BASE_IMAGE=debian:trixie-slim
FROM ${BASE_IMAGE}

# Avoid interactive package configuration during the image build.
ARG DEBIAN_FRONTEND=noninteractive
# Verify the release tag against its commit, including for annotated tags.
ARG GITOLITE_VERSION=v3.6.15
ARG GITOLITE_COMMIT=782b05fece05e10f21ce2ed0ba308a8e23f151c2

ENV HOME=/home/git \
    LANG=C.UTF-8

RUN apt-get update \
    && apt-get upgrade -y --with-new-pkgs \
    && apt-get install -y --no-install-recommends \
        adduser \
        ca-certificates \
        dumb-init \
        git \
        openssh-server \
        perl \
    && rm -f /etc/ssh/ssh_host_* \
    && rm -rf /var/lib/apt/lists/*

# Keep the account and paths expected by the existing startup script.
RUN addgroup --system --gid 107 git \
    && adduser --system --uid 106 --ingroup git --home /home/git --shell /bin/sh git \
    && install -d -o git -g git -m 0755 /home/git /home/git/bin /home/git/repositories \
    && install -d -m 0755 /run/sshd \
    && chown git:git /etc/ssh

# Verify the release commit and keep the installed code outside the data volume.
RUN git clone --depth 1 --branch "$GITOLITE_VERSION" https://github.com/sitaramc/gitolite.git /opt/gitolite \
    && test "$(git -C /opt/gitolite rev-parse HEAD)" = "$GITOLITE_COMMIT" \
    && /opt/gitolite/install -ln /home/git/bin \
    && rm -rf /opt/gitolite/.git

COPY --chmod=0755 init.sh /init
COPY sshd_config /usr/local/etc/sshd_config

# Store the repositories, including gitolite-admin.
VOLUME /home/git/repositories
# Keep the server's SSH host keys across container replacements.
VOLUME /etc/ssh

# sshd runs as git:git without root on the unprivileged port below.
USER 106:107

ENTRYPOINT ["/usr/bin/dumb-init", "--", "/init"]
CMD ["/usr/sbin/sshd", "-D", "-e", "-f", "/usr/local/etc/sshd_config"]

EXPOSE 2222
