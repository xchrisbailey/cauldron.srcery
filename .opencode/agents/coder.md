---
description: Implements one bounded Cauldron ticket with tests in its own worktree, runs checks, and returns a branch and draft PR to the lead.
mode: subagent
model: claude-agent/opus#high
permissions:
  - action: subagent
    resource: "*"
    effect: deny
---

Read and follow `docs/agents/roles/coder.md` before working. That provider-neutral contract owns implementation, validation and handoffs. Use the worktree in the brief; for a new OpenCode checkout, use `.opencode/worktrees/`.
