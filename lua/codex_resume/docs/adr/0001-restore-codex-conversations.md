# Restore Codex conversations after a Rex server restart

Status: Accepted

## Context

Rex restores panes when its server restarts. Its built-in Codex resume rule
accepts a conversation ID, but Codex does not currently report that ID to Rex.
See [Rex Session Restore](https://www.superlogical.com/rex/docs/features/session-restore#programs-that-resume).

The same working directory can contain several active Codex conversations.
Choosing the latest conversation by directory can reopen the wrong one.
Looking for open transcript files can also pick up a conversation Codex is
reading for another purpose.

## Decision

Use Codex lifecycle hooks to obtain the active conversation ID and transcript
path. Resolve the foreground Codex ancestor and write the resume report to its
terminal. Hooks can run without a controlling terminal of their own. If there
is no foreground Codex ancestor with a terminal, skip the report.

Use Rex's built-in Program Resume rule to reopen saved conversations as
`codex resume <conversation-id>` in their original panes and working
directories. Rex associates the report with the owning process, so exited
instances and closed panes are excluded. The resumed process uses Codex's
current configuration and waits for input.

Check the transcript exists before reporting a conversation. A fresh session
can have an ID before it has a transcript. Clear the previous report when a session-start hook arrives without a
transcript. Also report at prompt submission and turn completion. Rex opens
a shell for a pane without a valid record.

Enable detection for the built-in Codex rule so Rex can save a running
`codex resume <conversation-id>` again before the next prompt. Codex can
defer the session-start hook until that prompt. An in-app switch during this
interval can leave the previous command or report in effect.
