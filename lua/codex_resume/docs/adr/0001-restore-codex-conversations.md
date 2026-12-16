# Restore Codex conversations after a Rex server restart

Status: Proposed

## Context

Rex restores panes when its server restarts. Its built-in Codex resume rule
accepts a conversation ID, but Codex does not currently report that ID to Rex.
See [Rex Session Restore](https://www.superlogical.com/rex/docs/features/session-restore#programs-that-resume).

## Expected behavior

- Restore every Codex instance that was still open in a Rex pane when the server
  stopped. Exclude instances that had exited and panes that had closed.
- Run `codex resume <conversation-id>` in each instance's original pane and
  working directory. Two panes in the same directory can restore different
  conversations.
- Leave each restored conversation waiting for user input. Model and approval
  settings follow Codex's configuration at resume time.
- Open a shell in the saved working directory if the conversation ID is
  unavailable. Selecting the most recent conversation by directory could reopen
  a different conversation or assign the same conversation to multiple panes.

## Proposed integration

Associate each live Codex conversation ID with its Rex pane and register the
resume command with Rex. Let Rex restore the layout and launch saved commands.

Implementation needs to verify how to obtain the active conversation ID on
both fresh launches and manual resumes, how to identify the owning pane when
Codex uses a shared app server, and whether the plugin can register the command
with Rex's Program Resume Protocol.
