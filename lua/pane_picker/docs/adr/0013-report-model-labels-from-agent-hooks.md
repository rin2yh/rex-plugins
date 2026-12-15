# 13. Report model labels from agent hooks

## Context

Terminal process information cannot track model switches within an agent session. Rex's program status protocol has no model field, and Claude Code runs hooks without a controlling terminal so they cannot reliably send escape sequences.

## Decision

Have hooks report their model IDs to a Rex action using the pane ID from the environment. Store each report with the foreground process identity so a reused terminal does not normally show the previous agent's model. Session-end hooks clear the label.

## Consequences

Model labels are opt-in. The picker reads the foreground process for panes with a model report. Reports live in the plugin's Lua state, so a Rex configuration reload discards them until the next hook runs.

The picker keeps state and directory information on the first line and shows agent metadata below it. The snapshot is line-delimited for folding. The renderer sends each complete item to fzf as a NUL-delimited record so both display lines share one selection and one pane ID.
