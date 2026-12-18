# Fold with Vim key sequences

## Status

Accepted

## Context

Vim users fold with `za`, `zo`, `zc`, `zR` and `zM`, and expect the same keys in the picker. fzf binds single keys only and has no key sequences.

## Decision

A table value in `keys` makes the key a prefix: `z = { o = "open" }`. The table shape says which keys are sequences, so the picker does not guess from the key name, a prefix cannot also be a single key, and the second key can be any fzf key name. `setup` merges a table into the default table, and a string replaces it.

Pressing a prefix sets the fzf ghost string to its hex code. The input is hidden outside filter mode, so the ghost is never shown. Every key whose action depends on state, `enter`, `esc` and the second key of each sequence, uses one `transform` template:

- In filter mode it prints `PANE_PICKER_FILTER_<hex(key)>`. `enter` and `esc` have these entries, and the other keys are unbound in filter mode.
- Otherwise it prints `PANE_PICKER_KEY_<hex(ghost .. key)>`. With no prefix pending that is the key's own action. With a prefix pending and no such sequence, it prints `ignore`, as Vim cancels an unknown `z` command.

The template clears the ghost first, and every plain binding clears it too, so any bound key cancels a pending prefix. Only these keys run a shell. `j`, `k` and the other single keys stay internal fzf actions. Hex codes keep the environment variable names valid for any key.

After a fold, the cursor moves to the nearest row that stays visible: the row itself, then its tab, then its session. The fold script finds that row in the list from before the fold and prints `pos(N)` before `reload-sync`. With `--track` and `--id-nth`, a `pos` after the reload does not take effect, so fzf tracks the row that `pos` selected. The cursor is left alone while a query filters the list, because the row numbers differ.

`zc` on a pane folds its tab, as Vim closes the fold around the cursor. `zM` folds every session and tab in the last list, so `zo` then opens one level at a time.

## Consequences

- A config from before this change that bound `z` as a single key replaces the default sequences instead of failing.
- The footer lists `za` under Toggle. The other fold keys are in the README only, to keep the footer short.
- The fish shell runs these transforms too, so the template avoids `${VAR}` and grouping braces.
