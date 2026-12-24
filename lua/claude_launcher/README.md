# claude_launcher

Open Claude Code in a new tab of the current session, or in a split beside the focused pane.

The new tab or pane runs your usual login shell and types `claude` into it, so aliases, functions, and `PATH` from files like `.zshrc` apply. When you quit Claude Code, you are back at the shell prompt.

Requires the `claude` command, and `rex` on your login shell's `PATH`.

> [!IMPORTANT]
> To switch to the new tab, turn on **Remote Control** in Rex under **Settings → General → Client Info**.

## Usage

```lua
require("rex_pack").setup({
  {
    "rin2yh/rex-plugins",
    main = "claude_launcher",
    opts = { tab_key = "cmd+i", split_key = "cmd+shift+i" },
  },
})
```

`opts`:

- `tab_key`: the key that opens the tab.
- `split_key`: the key that splits the focused pane.
- `split_direction`: where `split_key` puts the new pane: `"right"`, `"left"`, `"down"`, or `"up"`. Defaults to `"right"`.
- `command`: the command line typed into the shell. Defaults to `"claude"`. For example, `"claude --continue"` continues the last conversation in the directory.

Keys you leave out are not bound. You can also bind the `claude_tab` and `claude_split` actions yourself, for example to split in a second direction:

```lua
rex.bind("ctrl+cmd+shift+i", "claude_split", { direction = "down" })
```

The tab or pane starts in the working directory of the focused pane. If Rex does not know that directory, it starts in your home directory.
