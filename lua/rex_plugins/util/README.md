# rex_plugins.util

Helpers shared by the plugins in this repository. It is not a plugin: it has no `setup` and is not loaded on its own.

```lua
local util = require("rex_plugins.util")
```

- `run(cmd)`: runs `rex.exec`. A missing command comes back as a failed result instead of `nil`, and trailing whitespace is trimmed from `stderr`.
- `exists(path)`: whether a file or directory can be opened.
- `expand(path)`: replaces a leading `~` with `$HOME`.
- `read_line(path)`: the first line of a file, or `nil` when it is missing.

[rex_pack](../../rex_pack) and [rex_bin_pack](../../rex_bin_pack) use it.
