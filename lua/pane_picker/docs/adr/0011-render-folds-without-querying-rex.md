# 11. Render pane picker folds from the last successful refresh

## Status

Accepted

## Context

Toggling a fold starts a Rex command to write the fold state, followed by a
full query across sessions. The displayed tree can lag behind repeated key
presses while the query gathers pane metadata.

## Decision

Fetch the fully expanded tree on open and on refresh. Publish each successful
snapshot through fzf and render its visible rows using the current fold state.
Handle folds locally so they do not need to wait for or cancel a Rex query.

## Consequences

Opening a folded row shows the metadata from the last successful refresh.
A refresh uses the fold state at render time, including changes made while the
query was running.
