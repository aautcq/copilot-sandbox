# Generic, repo-agnostic sandbox image for running GitHub Copilot CLI
# unattended (autopilot) against a mounted git worktree. Not tied to any
# project's own Dockerfile/compose setup - rebuild only when this file changes.
#
# Build:  podman build -t copilot-sandbox:latest ~/copilot-sandbox
#     or: docker build -t copilot-sandbox:latest ~/copilot-sandbox

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# Core tooling + common language runtimes used across repos.
# Extend this list if a specific project needs another runtime.
RUN apt-get update && apt-get install -y --no-install-recommends \
        git \
        curl \
        ca-certificates \
        gnupg \
        openssh-client \
        build-essential \
        python3 \
        python3-pip \
        openjdk-21-jdk-headless \
    && rm -rf /var/lib/apt/lists/*

# Node.js (LTS) - needed to install/run the Copilot CLI itself and most
# frontend tooling.
RUN curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*

# GitHub CLI (gh) - useful for PR/issue interactions.
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update && apt-get install -y --no-install-recommends gh \
    && rm -rf /var/lib/apt/lists/*

# GitHub Copilot CLI
RUN npm install -g @github/copilot

# Rootless Podman/Docker remap UIDs inside the container's user namespace,
# which trips git's "dubious ownership" check on bind-mounted directories
# even when they belong to the same host user. Safe to trust globally here:
# this container only ever touches the repo/worktree the user explicitly
# mounted in.
RUN git config --system --add safe.directory '*'

# Non-root user, matching a typical host UID/GID so bind-mounted files
# keep sane ownership. Overridable at `docker/podman run` time with --user.
RUN useradd -m -s /bin/bash sandbox
USER sandbox

# Working directory is set at `run` time (-w) by the copilot-sandbox script,
# since it must match the mounted worktree's real host path.
ENTRYPOINT ["copilot"]
