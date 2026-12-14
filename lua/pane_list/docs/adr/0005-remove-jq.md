# Remove the jq dependency

`rex do` serializes action results as JSON. A local Lua script can invoke the existing list action and write its result directly to stdout for fzf, keeping the action's return value available to other callers.

The watcher subscribes to Rex events with `rex.on`. The first relevant event starts a 0.3-second timer, and events during that window share one reload. This keeps the list updating even when events arrive continuously. The timer posts the reload command to fzf's Unix socket. The picker still excludes its own terminal events to avoid reload loops.
