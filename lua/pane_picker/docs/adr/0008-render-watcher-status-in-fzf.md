# 8. Render watcher status in fzf

## Status

Accepted

## Context

The Rex event watcher writes its startup status and diagnostics to stderr. While fzf owns the terminal, that output can overwrite the picker or run into its key hints.

## Decision

Send watcher stderr to the fzf header over the picker's existing Unix socket. Each message replaces the previous one, keeping the header to one status line. Retry briefly because the watcher can report its status before fzf starts listening.

## Consequences

- fzf draws the status above the pane list and keeps the key hints in the footer.
- The latest watcher diagnostic remains visible while the picker is open.
