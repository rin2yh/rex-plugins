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
- `keys`: key bindings inside the picker. They are merged over the defaults; pass `false` to remove a default key.
- `model`: set to `true` to show reported model IDs, or use a table to customize the labels. Defaults to `false`. See [Model labels](#model-labels).

Default `keys`:

| Key | Action |
| --- | --- |
| `j` / `k` | Move down / up |
| `space` | Fold or unfold a session or tab |
| `enter` | Jump to the selected pane |
| `/` | Show the filter input |
| `r` | Refresh the pane list |
| `q` | Close |

The picker loads the pane list when opened. Press `r` to pick up changes while it is open.

## Model labels

Set `model` in the plugin's `opts`. The picker shows the tool, model, and available effort on a second line. The pane state and working directory stay on the first line. A table enables model labels and maps reported model IDs to display names. Set an entry to `false` to hide that model. IDs without an entry are displayed as reported.

```lua
model = {
  ["gpt-5.4"] = "GPT-5.4",
  ["gpt-5.4-mini"] = false,
}
```

To report model IDs, add the bundled shell script as a command hook in the agent's settings. Use an absolute path to `lua/pane_picker/model-status.sh` in your checkout. The hook requires `jq` and runs in a Rex terminal. It leaves the agent's status and status message available for display.

| Agent | Settings file | Events for the command hook |
| --- | --- | --- |
| [Codex](https://learn.chatgpt.com/docs/hooks) | `~/.codex/hooks.json` | `SessionStart`, `UserPromptSubmit`, `Stop`, `SessionEnd` |
| [Claude Code](https://code.claude.com/docs/en/hooks) | `~/.claude/settings.json` | `SessionStart`, `PostModelSwitch`, `SessionEnd` |

For each event, add a command hook like this to its list under `hooks`:

```json
{
  "hooks": [
    {
      "type": "command",
      "command": "bash '/absolute/path/to/lua/pane_picker/model-status.sh'"
    }
  ]
}
```

Restart the agent after adding the hooks. In Codex, review and trust the hooks when prompted. Codex reports model switches on the next prompt. Claude Code reports the switch as it happens. When an agent does not include effort in its hook payload, the hook can use the latest matching Codex turn context in the supplied transcript. The effort is omitted when unavailable. Reloading the Rex configuration clears reported models until the next hook runs.

## How it works

```mermaid
sequenceDiagram
    actor User
    participant Client as Rex client
    participant CLI as Rex CLI

    User->>Client: Open the picker
    Client->>CLI: Request the pane list
    CLI->>CLI: Read panes across sessions and tabs from the Rex server
    CLI-->>Client: Return the pane list
    Client-->>User: Show the pane list
    User->>Client: Select a pane
    Client->>CLI: Pass the selection
    CLI->>CLI: Focus the pane on the Rex server
    CLI->>Client: Switch to its session and tab (Remote Control)
```

The pane list and selection UI run in `fzf` inside an overlay in the Rex client.
