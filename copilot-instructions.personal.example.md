# Personal workflow instructions (example)

This file is loaded alongside `copilot-instructions.sandbox.md` (concatenated
by `bin/copilot-sandbox`, generic file first). Use it for your own workflow
specifics that don't belong in the generic, tracked pipeline — e.g. how a
task maps to your issue tracker's ticket ID convention, or which design tool
to check for linked mockups.

Copy this file to `copilot-instructions.personal.md` (gitignored) and adapt
it. If that file doesn't exist, the sandbox just runs the generic pipeline
on its own — this is entirely optional.

---

## Example: Jira + Figma workflow

- If your first message contains a Jira ticket key, fetch its full content
  (summary, description, acceptance criteria, comments) via the Jira MCP
  tools (e.g. `getJiraIssue`, `searchJiraIssuesUsingJql`) before doing
  anything else. Treat the ticket as the primary task specification.
- If the ticket references a Figma file, frame, or design link, use the
  Figma MCP tools to pull that design context before starting
  implementation — e.g. `get_design_context`/`get_screenshot` for what the
  UI should look like, `get_variable_defs` for design tokens
  (colors/spacing/typography), `search_design_system`/`get_libraries` to
  find a specific component. Only read-only Figma tools should be allowed
  in your MCP config — this sandbox can retrieve design context but should
  never be able to create/edit/upload anything back to Figma.
- To seed a session with a ticket ID derived from the branch name yourself,
  just type it as your first message once dropped into the session, e.g.:
  `Fetch Jira issue PROJ-1234 via the Jira MCP tools, then follow your
  standing sandbox workflow instructions using that ticket as the task.`
