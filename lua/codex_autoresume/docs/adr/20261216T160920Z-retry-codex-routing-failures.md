# Retry Codex workspace routing failures during startup

Status: Accepted

## Context

Codex can exit during workspace routing discovery after Rex has successfully
started the saved command. A temporary failure can leave the user at a
shell prompt even when Rex has the right conversation ID.

## Decision

Offer bounded retries for workspace routing failures when starting Codex
or resuming a conversation. Keep retries optional because they also affect
manual launches in Rex. Retrying arbitrary commands could repeat work.
