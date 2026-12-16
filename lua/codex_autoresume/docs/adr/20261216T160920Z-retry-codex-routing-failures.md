# Retry Codex workspace routing failures during startup

Status: Accepted

## Context

Codex can exit during workspace routing discovery after Rex has successfully
started the saved command. Rex resolves the executable in the restored shell.
A launcher on that shell's PATH can observe the exit and retry the same command.

## Decision

Make the launcher optional because it also affects manual launches in Rex.
Limit retries to bare Codex and explicit conversation resumes that fail with
the observed routing error and exit status 1 within 30 seconds. Wait 1, 2, 4
and 8 seconds between attempts to allow connectivity to recover. Retrying
arbitrary commands could repeat work.

Rex can select the detected launcher over a conversation reported by its
child. When the launcher's exported PID matches the foreground process group
ID, report the conversation against that launcher so both records have the
same owner. Keep the child PID for pinning the conversation to one Codex
process.
