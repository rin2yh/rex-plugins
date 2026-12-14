# 9. Keep picker controls responsive during reloads

## Status

Accepted

## Context

With field-based tracking enabled, fzf blocks keyboard input while it searches a reloaded list for the previously focused item. Listing panes can take time because it queries Rex across sessions. The focused item may also disappear between updates.

## Decision

Disable field-based tracking and use fzf's synchronous list replacement for both watcher and fold reloads. The replacement waits for the new list to finish loading, leaving the existing rows available for navigation in the meantime.

## Consequences

- Users can move through the existing list while Rex prepares the next one.
- After an update, the cursor can land on a different item if rows have moved or disappeared.
