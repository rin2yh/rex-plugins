# rex_pack

Fetches plugins with git, adds them to `package.path`, and loads them. Like lazy.nvim, it can manage itself.

## Usage

After the code in the [repository README](../../README.md), pass a list of specs to `setup`:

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

Spec keys:

- `[1]`: `owner/repo` on GitHub, a git URL, or an absolute path. Optional when `dir` is set.
- `rev`: a tag or commit SHA. This repository uses `vX.Y.Z` tags.
- `dir`: a local directory to load instead of a clone. If it does not exist, `[1]` is cloned.
- `name`: the clone's directory name. Defaults to the repository name.
- `subdir`: check out only this directory, such as `lua/pane_picker`.
- `main`: the module to load. Its `setup` is called with `opts`, if it has one.
- `opts`: passed to `setup`.
- `bin`: the name of a binary to install from the repository's GitHub Releases. Its path is passed to `setup` as `opts.bin`. See [Binaries](#binaries).

Specs with the same `name` share one clone. If their `rev`s differ, the first one wins.

To check out only one plugin, set `subdir` and a new `name`:

```lua
{ "rin2yh/rex-plugins", name = "pane_picker", subdir = "lua/pane_picker", main = "pane_picker", opts = { open_key = "cmd+p" } }
```

Without `name`, the spec reuses the full `rex-plugins` clone from the repository README. Nothing is removed.

Specs that share a clone add their `subdir` to it. A spec without `subdir` checks out everything.

If a plugin fails to clone or load, rex_pack logs a warning and moves on. If `rev` fails to check out, it logs a warning and loads the current checkout.

## Binaries

A plugin that needs a compiled binary sets `bin`:

```lua
{ "rin2yh/rex-plugins", rev = "v1.0.0", main = "hello", bin = "hello" }
```

rex_pack reads the version from `lua/<bin>/VERSION` in the plugin's checkout and downloads `<bin>_<os>_<arch>.tar.gz` from the `v<version>` release into `~/.local/share/rex/bin/<bin>/<version>/`. It checks the file against the release's `checksums.txt`. This needs `curl`, `tar`, and `sha256sum` or `shasum`, and `[1]` must be a GitHub repository.

The download runs only when that version is missing, so the first start after a new version waits for it. After it installs, the older versions are removed.

If the download or the checksum fails, rex_pack logs a warning and passes the newest installed version. With none installed, `opts.bin` is `nil`.

When the plugin is loaded from `dir`, a build at `<dir>/bin/<bin>` is used instead of a download.

## Updating

`update` runs `git pull --ff-only` on each clone. It skips specs with `rev` and specs loaded from `dir`. A binary set with `bin` follows on the next `setup`, when `VERSION` has changed.

```lua
require("rex_pack").update({
  { "rin2yh/rex-plugins", main = "pane_picker" },
})
```
