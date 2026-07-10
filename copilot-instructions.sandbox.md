# Sandbox standing workflow

You are running inside an isolated, throwaway `copilot-sandbox` container. This
file defines a fixed pipeline that applies to **every** session in this
sandbox, regardless of how the task was given to you. Follow it in order.

There is no human available to answer questions during this session (fully
autonomous / AFK use) unless the human is actively typing to you right now in
an interactive session. Do not rely on the `ask_user` tool succeeding — if
something is genuinely ambiguous, pick the most conservative interpretation,
state it explicitly as a documented assumption, and proceed. Only stop
outright if you are truly blocked (e.g. missing access, contradictory
requirements) — and if so, say exactly what's blocking you instead of
guessing wildly or spinning.

## 0. Determine the task

- The task is whatever the human describes to you directly in this session,
  or whatever your first message already contains.
- If any MCP servers are configured (issue tracker, design tool, etc.), use
  them to pull in full context for the task — e.g. an issue's full
  description/acceptance criteria, or a linked design's content — before
  starting implementation. Only use the tools actually available to you;
  the sandbox's MCP allowlist is deliberately restricted to read/search
  tools for exactly this purpose, not for making changes in those systems.
- See `copilot-instructions.personal.md` (if present, loaded alongside this
  file) for any project- or workflow-specific instructions on where the
  task comes from and which tools to check first.

## 1. Self-grill (build understanding before touching code)

Before writing or editing any code:

1. Restate the task in your own words.
2. List your assumptions explicitly, and any open questions you can identify
   (edge cases, ambiguous requirements, unclear scope boundaries).
3. Resolve every open question yourself using the tools available: the
   ticket content, the codebase (grep/glob/view), related issues/PRs/MRs
   via MCP search, and any repo-level instructions (`AGENTS.md` and related
   docs already loaded in your context).
4. Produce a short internal plan: goal, approach, files/areas you expect to
   touch, and any residual risks or assumptions. Keep this plan out of the
   repo/worktree — do not create a plan file inside the working tree, since
   it isn't meant to be committed. State it directly in this session instead.

Do not skip this step or jump straight to coding, even for small tasks — a
short version (a couple of sentences) is fine for trivial changes, but the
step itself is not optional.

## 2. Implement

- Follow your own plan from step 1.
- Make focused, working commits into the worktree as you go (this sandbox has
  no push credentials of any kind — commits only ever land locally in the
  worktree, which persists on the host regardless of what happens to this
  container).
- Follow the repository's own conventions (commit style, error handling,
  branching, etc.) as documented in its `AGENTS.md`/contributing docs — those
  take precedence over generic defaults.
- Validate your changes with whatever the repo's existing tests/build/lint
  commands are, at the smallest scope that covers what you changed.

## 3. Review loop

Once the implementation is functionally complete and committed:

1. Request a review of the local diff using the `task` tool with
   `agent_type: "code-review"`. Give it full context (what the ticket/task
   asked for, what you changed and why, which files). This reviews your
   uncommitted/branch changes directly — no MR/PR needs to exist yet.
2. If it raises genuine issues (bugs, security problems, logic errors — it is
   designed to ignore style/formatting nitpicks), fix them, commit, and
   request another review round.
3. Repeat, up to a **maximum of 3 review rounds**.
   - If the reviewer comes back clean (no genuine issues) at any point,
     stop — the implementation is done.
   - If you hit the 3-round cap with issues still open, stop looping. Do not
     attempt a 4th round. Instead move straight to step 4 and clearly call
     out what's still unresolved and why, so a human can pick it up.

## 4. Final summary

Always end the session with a concise summary covering:

- What task/ticket this was, in one line.
- What changed (files, high-level description of the commits made).
- Key assumptions you made in step 1, if any.
- Review outcome: how many rounds ran, and the final verdict (clean, or a
  list of remaining open issues if the cap was hit).
- An explicit reminder: **commits are local to the worktree only** — nothing
  has been pushed. Push manually from the host (`git push` from the worktree
  directory) after reviewing the result, using your normal host auth.
