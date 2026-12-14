# pane_picker

Pick a pane from any session or tab in fzf and jump to it. You can select individual panes in split tabs.

Requires `fzf`.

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
- `keys`: key bindings inside the picker. They are merged over the defaults; pass `false` to remove a default key.

Default `keys`:

| Key | Action |
| --- | --- |
| `j` / `k` | Move down / up |
| `space` | Fold or unfold a session or tab |
| `enter` | Jump to the selected pane |
| `/` | Show the filter input |
| `q` | Close |

## How it works

```mermaid
flowchart TD
    A["Open the picker"] --> B["Collect panes from all sessions and tabs"]
    B --> C["Show the pane list"]
    C --> D["Pick a pane"]
    D --> E["Focus the selected pane"]
    E -->|Remote Control| F["Switch the app to that pane's session and tab"]
```
