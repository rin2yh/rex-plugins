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

The picker reads Rex's session and tab layouts and shows their panes in fzf.
When you select a pane, `rex focus` tells the Rex server which pane to focus.
The picker then runs `session.select` on the Rex client that opened it, so that
client displays the selected session and tab. Remote Control lets the picker
send that second command to the client.
