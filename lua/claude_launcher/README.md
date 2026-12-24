# claude_launcher

Open a new tab in the current session with Claude Code running in it.

The tab runs your usual login shell and types `claude` into it, so aliases, functions, and `PATH` from files like `.zshrc` apply. When you quit Claude Code, you are back at the shell prompt.

Requires the `claude` command, and `rex` on your login shell's `PATH`.

> [!IMPORTANT]
> To switch to the new tab, turn on **Remote Control** in Rex under **Settings → General → Client Info**.

## Usage

```lua
require("rex_pack").setup({
  { "rin2yh/rex-plugins", main = "claude_launcher", opts = { open_key = "cmd+i" } },
})
```

`opts`:

- `open_key`: the key that opens the tab. If you leave it out, no key is bound. You can also bind the `claude_tab` action yourself.
- `command`: the command line typed into the shell. Defaults to `"claude"`. For example, `"claude --continue"` continues the last conversation in the directory.

The tab starts in the working directory of the focused pane. If Rex does not know that directory, it starts in your home directory.
