# pane_picker_go

Pick a pane from any session or tab and jump to it. The picker is a Go program that Rex runs as a block plugin, so it needs no fzf. Each pane in a split tab has its own row.

Requires a Rex that runs block plugins: Rex Server 1.1 previews or newer. On Rex 1.0, use [pane_picker](../pane_picker).

> [!IMPORTANT]
> To jump to a pane, turn on **Remote Control** in Rex under **Settings → General → Client Info**.

> [!WARNING]
> Rex calls its block plugin protocol experimental. This plugin follows it as recorded from Rex Server 1.1.0-preview.5 and may need an update when Rex changes it.

## Usage

Set `bin` on the spec, and [rex_bin_pack](../rex_bin_pack) installs the program:

```lua
require("rex_pack").setup({
  { "rin2yh/rex-plugins", main = "pane_picker_go", bin = "pane_picker_go", opts = { open_key = "cmd+p" } },
})
```

`opts`:

- `open_key`: the key that opens and closes the picker. You can also bind the `pane_picker_go` action yourself.
- `bounds`: the picker's position and size as fractions of the screen, `{ x, y, width, height }`. Defaults to `{ 0.25, 0.15, 0.5, 0.6 }`.
- `keys`: maps keys to actions. Merged with the defaults. Set a key to `false` to remove it. A key made of one character typed twice, like `gg`, runs its action when that character is pressed twice in a row. Restart the Rex server after a change, because the program reads the keys when it starts.

`setup` raises an error when `bin` is missing or Rex runs no block plugins.

Default `keys`:

| Key | Action | What it does |
| --- | --- | --- |
| `j` / `k` | `down` / `up` | Move down / up |
| `gg` / `G` | `first` / `last` | Move to the top / bottom |
| `l` / `h` | `next_session` / `prev_session` | Jump to the next session / back to the start of this or the previous session |
| `space` | `toggle` | Fold or unfold a session or tab |
| `R` / `M` | `open_all` / `close_all` | Unfold / fold every session and tab |
| `enter` | `select` | Jump to the selected pane |
| `/` | `filter` | Show the filter input |
| `r` | `refresh` | Reload the pane list |
| `q` | `quit` | Close |
| `?` | `help` | Open or close a drawer at the bottom that lists the keys not in the footer |

The arrow keys and `ctrl-c` always work. Other key names are `space`, `enter`, `esc`, `tab`, and `ctrl-a` to `ctrl-z`. For example, to close with `esc` and move with `ctrl-n` / `ctrl-p`:

```lua
opts = { keys = { esc = "quit", ["ctrl-n"] = "down", ["ctrl-p"] = "up" } }
```

In the filter input, type words to filter. A pane stays when its session, tab, title, state, and detail together hold every word, ignoring case. `enter` jumps and `esc` leaves the filter.

The list loads when the picker opens. Press `r` to reload it.

## How it works

```mermaid
sequenceDiagram
    actor User
    participant Client as Rex client
    participant Server as Rex server
    participant Picker as pane_picker_go
    participant CLI as Rex CLI

    Server->>Picker: Start from rex.plugin, with the keys
    User->>Client: Press the open key
    Client->>Server: Open a layer with the picker's block
    Server->>Picker: Create the block and open its terminal
    Picker->>CLI: rex api call: sessions, tabs, panes
    Picker-->>User: Draw the pane list
    User->>Picker: Select a pane
    Picker->>CLI: session.focus_block, then session.select
    CLI->>Client: Switch to its session and tab (Remote Control)
    Picker->>Server: Done, close the block
```

The Rex server starts the program, so `rex` must be on the server's `PATH`. If it is not, the picker's footer says so.
