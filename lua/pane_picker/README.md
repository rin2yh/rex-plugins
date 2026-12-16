# pane_picker

Pick a pane from any session or tab in fzf and jump to it. You can select individual panes in split tabs.

Requires `fzf`. Refresh (`r`) requires fzf 0.73.0+. On older versions, refresh is disabled with a footer warning; all other keys work as usual.

> [!IMPORTANT]
> Enable **Remote Control** in Rex under **Settings → General → Client Info** to jump to the selected pane. See [How it works](#how-it-works).

## Usage

```lua
require("rex_pack").setup({
  { "rin2yh/rex-plugins", main = "pane_picker", opts = { open_key = "cmd+p" } },
})
```

`opts` takes these keys:

- `open_key`: the key that opens the picker. You can also bind the `pane_picker` action yourself.
- `bounds`: where the picker appears, as fractions of the screen: `{ x, y, width, height }`. Defaults to `{ 0.25, 0.15, 0.5, 0.6 }`.
- `keys`: key bindings inside the picker, as a table from a key to an action name. They are merged over the defaults. Pass `false` to remove a default key.

Default `keys`:

| Key | Action name | What it does |
| --- | --- | --- |
| `j` / `k` | `down` / `up` | Move down / up |
| `space` | `toggle` | Fold or unfold a session or tab |
| `enter` | `select` | Jump to the selected pane |
| `/` | `filter` | Show the filter input |
| `r` | `refresh` | Refresh the pane list |
| `q` | `quit` | Close |

For example, to close with `esc` and move with `ctrl-n` / `ctrl-p`:

```lua
opts = { keys = { esc = "quit", ["ctrl-n"] = "down", ["ctrl-p"] = "up" } }
```

While the filter input is shown, type to filter the list. `enter` jumps to the selected pane, and `esc` hides the input. The other keys in `keys` are off until the input is hidden. Letters such as `j` and `q` type into it.

The picker loads the pane list when opened. Press `r` to pick up changes while it is open. Pressing the open key again while the picker is open closes it.

## How it works

```mermaid
sequenceDiagram
    actor User
    participant Client as Rex client
    participant Picker as fzf overlay
    participant CLI as Rex CLI

    User->>Client: Press the open key
    Client->>Picker: Open fzf in an overlay
    Picker->>CLI: rex do list.lua
    CLI->>Client: Run the pane_picker_lines action
    Client-->>CLI: Panes across sessions and tabs
    CLI-->>Picker: The pane list
    Picker-->>User: Show the pane list
    User->>Picker: Select a pane
    Picker->>CLI: rex focus, then session.select
    CLI->>Client: Switch to its session and tab (Remote Control)
    Picker->>Client: Close the overlay
```

The pane list and selection UI run in `fzf` inside an overlay in the Rex client. Folding re-renders the last list without asking Rex again.
