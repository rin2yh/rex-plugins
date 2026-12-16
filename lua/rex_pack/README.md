# rex_pack

A loader that fetches plugins with git, adds them to `package.path`, and loads them. Like lazy.nvim, it can manage itself too.

## Usage

After the bootstrap lines in the [repository README](../../README.md), pass a list of specs to `setup`:

```lua
require("rex_pack").setup({
  {
    "rin2yh/rex-plugins",
    dir = "~/workspace/rex-plugins",
    main = "pane_picker",
    opts = { open_key = "cmd+p" },
  },
})
```

A spec takes these keys:

- `[1]`: `owner/repo` on GitHub, a git URL, or an absolute path to a local repository. It can be omitted when `dir` is set.
- `rev`: a tag or commit SHA to pin to. This repository is tagged `vX.Y.Z`.
- `dir`: a local directory. When it exists, it is loaded instead of a clone. When it does not exist and `[1]` is set, `[1]` is cloned.
- `name`: the directory name to clone into. Defaults to the repository name.
- `subdir`: a directory in the repository, such as `lua/pane_picker`. Only that directory is checked out, using a partial clone and sparse checkout.
- `main`: the module to load. If it has `setup`, it is called with `opts`.
- `opts`: the table passed to `setup`.

Specs with the same `name` share a single clone, which holds one version. If they ask for different `rev`s, the first one is used.

To check out just one plugin from this repository, use `subdir` with a `name` of its own:

```lua
{ "rin2yh/rex-plugins", name = "pane_picker", subdir = "lua/pane_picker", main = "pane_picker", opts = { open_key = "cmd+p" } }
```

Set `name`, because the bootstrap in the repository README clones the whole repository as `rex-plugins`. A spec with the default name uses that clone, which keeps every plugin checked out. `subdir` only narrows a clone that rex_pack created with `subdir`.

Specs that share a clone add their `subdir` to it. A spec without `subdir` checks out the whole repository.

A plugin that fails to clone or load is skipped with a warning in the log. It does not stop other plugins or Rex from starting. If checking out `rev` fails, the plugin still loads from the current checkout, with a warning.

## Updating

`update` pulls the clones of the given specs with `git pull --ff-only`. Specs with `rev` and specs loaded from `dir` are left alone.

```lua
require("rex_pack").update({
  { "rin2yh/rex-plugins", main = "pane_picker" },
})
```
