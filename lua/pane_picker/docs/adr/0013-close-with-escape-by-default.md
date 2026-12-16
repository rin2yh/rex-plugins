# 13. Close with Escape by default

## Status

Accepted

## Context

Escape is the usual way to dismiss an overlay. Outside filter mode, the picker ignored Escape unless the user bound it to `quit`, so pressing it did nothing.

## Decision

Bind `esc` to `quit` in the default keys. In filter mode, Escape still hides the input first, as in ADR 4. A second Escape closes the picker. Users who want the old behavior set `esc = false`.

## Consequences

- The footer lists `esc/q` for Quit.
- Escape out of filter mode followed by a quick second Escape closes the picker.
