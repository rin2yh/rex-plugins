# Fold with Vim key sequences

## Status

Accepted

## Context

Vim users fold with `za`, `zo`, `zc`, `zR` and `zM`, and expect the same keys in the picker. fzf binds single keys only and has no key sequences.

## Decision

A two-character key in `keys` is a sequence, except fzf key names of that length (`up`, `bs`, `f1` to `f9`). The first key sets the fzf ghost string to its hex code as the pending prefix. The input is hidden outside filter mode, so the ghost is never shown. The second key runs a `transform` that reads `FZF_GHOST`, clears it, and prints the sequence action from `PANE_PICKER_SEQ_<hex>`, or its own single-key action from `PANE_PICKER_KEY_<hex>`. Every other binding clears the ghost first, so any key cancels a pending prefix.

Only the second key of a sequence runs a shell. `j`, `k` and the other keys stay internal fzf actions. A prefix cannot also be a single key or the second key of a sequence, and the picker reports the conflict before it opens. When `setup` binds a single key that starts default sequences, those defaults are dropped, so a config that bound `z` before this change keeps working.

`zo` and `zc` change one row. `zc` on a pane folds its tab, as Vim closes the fold around the cursor. `zM` folds every session and tab in the last list, so `zo` then opens one level at a time. When `zc` or `zM` hides the row under the cursor, the picker first moves to the row that gets folded, the tab or the session, because fzf keeps the old index when the tracked row is gone and the cursor would land on an unrelated row. With a filter query the match list differs from the render, so the cursor is left as is.

On an old fzf, sequence actions bound to refresh are turned off like `enter` and `esc` ([Turn off refresh on fzf before 0.73.0](20261215T153132Z-turn-off-refresh-on-old-fzf.md)).

## Consequences

- Hex codes keep the environment variable names valid for any key character.
- The footer lists `za` under Toggle. The other fold keys are in the README only, to keep the footer short.
