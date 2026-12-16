# Retry Codex workspace routing failures during startup

Status: Accepted

## Context

Codex can exit during workspace routing discovery after Rex has successfully
started the saved command. A temporary failure can leave the user at a
shell prompt even when Rex has the right conversation ID.

## Decision

Limit retries to restored Codex sessions. Changing command lookup for the
whole shell would also affect manual launches. Rex's fixed restart commands
cannot pass through a variable conversation ID, so use an optional zsh
integration that preserves the original arguments. Leave normal restoration
in place when the shell integration is unavailable.
