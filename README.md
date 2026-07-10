# copilot-sandbox

A generic, repo-agnostic sandbox for running GitHub Copilot CLI unattended
("AFK"/autopilot) against any git repo, isolated from your host and from
production credentials/services.

Not tied to any project's own Dockerfile/compose setup — this is a single
image + script you maintain once and reuse across all your repos.

## How it works

```
copilot-sandbox <branch> [repo-path] [--yolo] [--yolo-timeout=<seconds>]
```

1. Creates (or reuses) a **sibling git worktree** next to the target repo,
   e.g. for `~/dev/foo` and branch `my-branch` it creates
   `~/dev/foo-my-branch/`. This is a real, linked working directory backed
   by the same `.git` object database as the original repo — any commits
   made inside the container land directly in your host's git history. It
   always persists on the host, independent of the container's lifecycle.
2. Builds `copilot-sandbox:latest` from `Containerfile` on first run
   (rebuild manually with `podman build -t copilot-sandbox:latest .` after
   editing the Containerfile).
3. Launches a container (Podman preferred if installed, Docker as fallback)
   with the worktree bind-mounted, plus your Copilot config and package
   manager caches, and drops you into an interactive `copilot` CLI session.
4. The container is **always removed on exit** (`--rm`) — clean slate every
   run. The worktree/branch is never touched by this.

## One-time setup

```bash
# Make the script runnable from anywhere:
echo 'export PATH="$HOME/copilot-sandbox/bin:$PATH"' >> ~/.bashrc   # or ~/.zshrc
source ~/.bashrc

# Copilot CLI auth (see "Copilot CLI auth" below for why this is needed):
cp ~/copilot-sandbox/.env.example ~/copilot-sandbox/.env
chmod 600 ~/copilot-sandbox/.env
$EDITOR ~/copilot-sandbox/.env   # fill in COPILOT_GITHUB_TOKEN

# MCP servers (optional — only needed if you want the agent to reach an
# issue tracker, design tool, etc.):
cp ~/copilot-sandbox/mcp-config.sandbox.example.json ~/copilot-sandbox/mcp-config.sandbox.json
cp ~/copilot-sandbox/mcp-config.sandbox.readonly.example.json ~/copilot-sandbox/mcp-config.sandbox.readonly.json
$EDITOR ~/copilot-sandbox/mcp-config.sandbox.json            # your real servers + full allowlist
$EDITOR ~/copilot-sandbox/mcp-config.sandbox.readonly.json   # same servers, read-only allowlist (used in --yolo)

# Personal workflow instructions (optional — see
# "Standing workflow pipeline" below):
cp ~/copilot-sandbox/copilot-instructions.personal.example.md ~/copilot-sandbox/copilot-instructions.personal.md
$EDITOR ~/copilot-sandbox/copilot-instructions.personal.md
```

Both `mcp-config.sandbox*.json` and `copilot-instructions.personal.md` are
gitignored — they're expected to hold your own server URLs/tool choices and
workflow, not meant to be committed. Without them, the sandbox still works:
it just runs with the host's unrestricted MCP config (or none) and the
generic pipeline only.

## Usage

```bash
cd ~/dev/my-repo
copilot-sandbox <issue-id>-my-feature
```

Or from anywhere, pointing at a repo explicitly:

```bash
copilot-sandbox <issue-id>-my-feature ~/dev/my-repo
```

Add `--yolo` for unattended/AFK use (see "`--yolo` mode" below):

```bash
copilot-sandbox <issue-id>-my-feature --yolo
```

When you're done, exit the CLI (`ctrl+d` or `/exit`) — the container is
removed automatically. To clean up a worktree once its branch is merged:

```bash
cd ~/dev/my-repo   # original repo
git worktree remove ../my-repo-<issue-id>-my-feature
```

## What's mounted

| Host path                                     | Container path                            | Mode |
|------------------------------------------------|--------------------------------------------|------|
| `<repo-root>`                                  | same path (real host path)                | ro   |
| `<repo-root>/.git`                             | same path                                 | rw   |
| `<repo-root>/.git/hooks`                       | same path                                 | ro   |
| `<worktree>`                                   | same path (real host path)                | rw   |
| `~/.copilot`                                   | `/home/sandbox/.copilot`                  | rw   |
| `~/.gitconfig`                                  | `/home/sandbox/.gitconfig`                | ro   |
| `~/.npm`, `~/.cache/pip`, `~/.m2`, `~/.gradle` | same path                                 | rw   |
| `mcp-config.sandbox.json`                      | `/home/sandbox/.copilot/mcp-config.json`  | ro   |
| `copilot-instructions.sandbox.md` + `copilot-instructions.personal.md` | `/home/sandbox/.copilot/copilot-instructions.md` (concatenated) | ro |

Notes:
- The repo root and worktree are mounted at their **real host paths**, not
  remapped — a git worktree's `.git` file stores an absolute host path
  pointer to the main repo's `.git/worktrees/<name>` admin dir, so both
  must resolve identically inside and outside the container for git to
  work.
- The repo root is **read-only** except `.git` (needed for `git commit`
  etc. from the worktree to write into the shared object store/refs), and
  `.git/hooks` is carved back to read-only beneath that so the agent can't
  plant a hook that would silently execute on your host later. The agent
  can only ever write inside the worktree.
- Rootless container UID namespaces don't map 1:1 to the host user, which
  breaks both git's ownership check and file write permissions. The script
  handles this with `--userns=keep-id` (Podman) or
  `--user "$(id -u):$(id -g)"` (Docker), and the image sets
  `git config --system safe.directory '*'`.
- `mcp-config.sandbox.json` and the combined instructions file are layered
  *on top of* the `~/.copilot` mount (mounted after, so they override just
  those files) — you get your OAuth session, but a restricted tool list and
  the sandbox's own pipeline instructions. See "Security model" and
  "Standing workflow pipeline" below.
- `~/.ssh` and `~/.config/gh` are **never mounted** — see "Security model".

## Copilot CLI auth

`copilot login`'s default flow stores its token in your **OS credential
store** (gnome-keyring/dbus session on Linux), which isn't reachable inside
the container. Instead, use Copilot CLI's own documented mechanism for this
case: a token via the `COPILOT_GITHUB_TOKEN` environment variable (checked
before any stored credentials). Create a **fine-grained PAT** at
<https://github.com/settings/personal-access-tokens> with only the
**"Copilot Requests"** permission — no repo/code/admin scopes needed, since
repo access comes from the mounted worktree, not this token. Classic PATs
(`ghp_...`) are not supported. Put it in `~/copilot-sandbox/.env` (see
"One-time setup"); the script loads it via `--env-file`.

MCP OAuth is handled separately — see "MCP OAuth: D-Bus /
gnome-keyring passthrough" below.

## Security model

- **No static API tokens for MCP servers that support OAuth.** Access goes
  through MCP servers, already OAuth-authenticated on the host — the
  session is reused inside the container (see "MCP OAuth" below). Nothing
  to rotate, nothing in plain text on disk.
- **Restricted MCP tool allowlist.** `mcp-config.sandbox.json` overrides
  the host's unrestricted `"tools": ["*"]` config with an explicit list
  that excludes destructive/state-changing tools — see
  `mcp-config.sandbox.example.json` /
  `mcp-config.sandbox.readonly.example.json` for the pattern (adapt to
  whatever MCP servers you actually use: keep read/search/comment tools,
  drop anything that deletes, force-modifies, or otherwise changes state
  you don't want an unattended agent touching).
  - In `--yolo` mode the allowlist swaps to a stricter read-only variant —
    see "`--yolo` mode" below.
- **No SSH/gh credentials of any kind enter the container.** Git push
  happens outside the sandbox entirely: the sandbox can only `git commit`
  locally into the worktree; you `git push` from the host afterward using
  your normal auth. This removes the credential-exfiltration risk entirely
  and pairs naturally with AFK use — the agent works unattended, you still
  gate what actually leaves the machine.
- **Read-only repo root + `.git/hooks`** — see "What's mounted" above.
- **No `--network=host`.** The container runs on its own default bridged
  network namespace; MCP auth doesn't need host networking (see "MCP
  OAuth" below), so the container's reach into other local/host services
  stays isolated.

## Requirements

- `git`
- Podman (preferred) or Docker
- An existing Copilot CLI login/config at `~/.copilot` (reused inside the
  container via the rw mount above)
- A `COPILOT_GITHUB_TOKEN` in `~/copilot-sandbox/.env` (see "Copilot CLI
  auth")

## MCP OAuth: D-Bus / gnome-keyring passthrough

Copilot CLI caches MCP OAuth **access/refresh tokens** in your OS keychain
(gnome-keyring on Linux, via the Secret Service D-Bus API) —
`~/.copilot/mcp-oauth-config/*.json` only holds OAuth client-registration
metadata, not the tokens themselves. A container has no keyring/D-Bus
session of its own, so without help it would attempt a fresh OAuth flow —
which fails anyway, since the container has no browser to launch.

Fix: bind-mount the host's D-Bus session socket (`/run/user/<uid>/bus`)
into the container and set `DBUS_SESSION_BUS_ADDRESS` to match. Copilot
CLI's credential code implements the D-Bus/Secret Service protocol
natively, so this lets the container read your **already-authorized**
tokens directly — no fresh OAuth handshake or browser needed inside the
sandbox.

## `--yolo` mode

`copilot-sandbox <branch> --yolo` auto-approves tool calls
(`--allow-all-tools --allow-all-urls`) so the session can run unattended —
deliberately not the bundled `--yolo`/`--allow-all` flag, which also
disables Copilot's own path verification (`--allow-all-paths`). Keeping
that verification on is a real extra layer on top of the read-only
repo-root mount, and it also gates the shell tool itself (a command
referencing a path outside the workspace is blocked outright, since
there's no one to prompt in non-interactive mode).

Since there's no human checkpoint before each tool call in this mode:
- The MCP allowlist swaps to a stricter **`mcp-config.sandbox.readonly.json`**:
  only search/get tools — no create/comment/modify tools.
- The whole run is wrapped in `timeout --kill-after=10 <seconds>` (default
  7200s/2h, override with `--yolo-timeout=<seconds>`), so an unattended
  session can't run forever.

Git push still isn't possible from inside the sandbox at all (see
"Security model" above) — so an unattended `--yolo` run can commit locally
but never push, by construction, not just by policy.

## Standing workflow pipeline

Every sandbox session — `--yolo` or not — follows the same fixed pipeline,
defined in `copilot-instructions.sandbox.md` (generic, tracked in git) and
optionally extended by `copilot-instructions.personal.md` (your own
workflow specifics, gitignored — see
`copilot-instructions.personal.example.md`). Both are concatenated and
mounted read-only over the container's global instructions — your host's
own instructions file is untouched, and the repo's own `AGENTS.md` still
loads normally alongside it:

1. **Determine the task** — from whatever you type once dropped into the
   session, or from your personal instructions if you've set up a
   convention for deriving it (e.g. from an issue tracker). If any MCP
   servers are configured, the agent pulls in relevant context (issue
   details, linked design files, etc.) as part of understanding the task.
2. **Self-grill** — before writing any code, the agent restates the task,
   lists its assumptions and open questions, and resolves them itself using
   the task description, the codebase, and any configured MCP search.
   There's no human to ask in an unattended run, so it picks the most
   conservative interpretation and documents it rather than guessing wildly
   or stalling — genuinely blocking gaps are called out explicitly instead.
3. **Implement** — commits land locally in the worktree only.
4. **Review loop** — the agent requests a review of its own diff from the
   CLI's built-in `code-review` subagent (no PR/MR needs to exist for this),
   fixes genuine issues, and re-reviews — capped at **3 rounds**. If still
   unresolved at the cap, it stops and writes a summary of what's left
   instead of looping forever.
5. **Final summary** — task, what changed, assumptions made, review
   outcome, and a reminder that push is a manual step from the host.

This intentionally doesn't reuse a personal interview-style skill (built to
interview a human — no human is available here) or an agent built to review
an existing PR/MR by ID (the wrong shape for a local pre-push loop). The
self-grill and review-loop steps are written directly into the sandbox
instructions instead.

## macOS notes

This sandbox is built and tested on Linux; macOS support is best-effort.
Known differences/requirements:
- Podman machine or Docker Desktop (both run a Linux VM under the hood) —
  `--userns=keep-id`/`--user "$(id -u):$(id -g)"` are expected to still
  work correctly through that VM.
- Install GNU coreutils (`brew install coreutils`) so `gtimeout` is
  available for the `--yolo` wall-clock cap — without it, `--yolo` runs
  with no timeout (a warning is printed).
- No D-Bus/gnome-keyring passthrough: macOS has no D-Bus session bus, so
  MCP OAuth session reuse doesn't work the way it does on Linux. Any MCP
  server that needs auth will need a static token/header in your MCP
  config instead (`mcp-config.sandbox*.json`) on macOS.

## Further improvements to do

- **Network egress allowlisting.** Route container traffic through a
  domain-allowlisted forward proxy so the sandbox can't reach arbitrary
  hosts. Rootless Podman here can't reach host-loopback services via the
  bridge network, so this needs a proxy sidecar container on a shared
  user-defined network (Copilot CLI already respects `HTTPS_PROXY`/
  `HTTP_PROXY`). Needs incremental testing (permissive + logging first) to
  get the domain allowlist right without breaking the CLI.
- **Verify server-side branch protection.** Confirm `main`/`dev` are
  protected against direct pushes/merges in your git host's project
  settings, as a backstop independent of this sandbox's own restrictions.
