# Route refresh through one variable

## Status

Accepted

## Context

[Turn off refresh on fzf before 0.73.0](archived/20261215T153132Z-turn-off-refresh-on-old-fzf.md) passed the refresh bindings and the old-fzf bindings in separate variables, and compared the variables that `enter` and `esc` read with the refresh action. Key sequences add more keys whose action is chosen at run time, and each would need the same comparison.

## Decision

The `refresh` action prints `$PANE_PICKER_REFRESH` from a `transform`. The picker script sets that variable before starting fzf: the `bg-transform` refresh action on fzf 0.73.0 or later, and `ignore` on older fzf. The script also adds the `start` binding that loads the list, with `bg-transform` or `transform` to match. Every key bound to `refresh`, plain or chosen at run time, reads the same variable.

On older fzf the footer still names the fzf bug and leaves out the refresh hint, as before.

## Consequences

- Turning refresh off is one assignment, with no scan of the other variables.
- Pressing a refresh key starts one more shell, to print the variable.
