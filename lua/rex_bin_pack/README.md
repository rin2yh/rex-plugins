# rex_bin_pack

Installs a plugin's compiled binary from GitHub Releases and returns its path. It is separate from [rex_pack](../rex_pack), which needs only git.

## Requirements

`curl`, `tar`, and `sha256sum` or `shasum`.

## Usage

With rex_pack, set `bin` on the spec. The path arrives in `setup` as `opts.bin`:

```lua
require("rex_pack").setup({
  { "rin2yh/rex-plugins", rev = "v1.0.0", main = "hello", bin = "hello" },
})
```

To call it yourself, pass `ensure` the same spec and the plugin's checkout. It uses [rex_plugins.util](../rex_plugins/util), which is on `package.path` after the code in the [repository README](../../README.md):

```lua
local path = require("rex_bin_pack").ensure({ "rin2yh/rex-plugins", bin = "hello" }, checkout)
```

Spec keys:

- `[1]`: `owner/repo` on GitHub, or a GitHub clone URL. Optional when `dir` has a local build.
- `bin`: the name of the binary.
- `dir`: a local checkout. A build at `<dir>/bin/<bin>` is used instead of a download.
- `name`: used in log messages. Defaults to `bin`.

## How it works

rex_bin_pack reads the version from `VERSION` at the root of the checkout and downloads `<bin>_<os>_<arch>.tar.gz` from the `v<version>` release into `~/.local/share/rex/bin/<bin>/<version>/`. It checks the file against the release's `checksums.txt`.

The download runs only when that version is missing, so the first start after a new version waits for it. After it installs, the older versions are removed.

If the download or the checksum fails, rex_bin_pack logs a warning and returns the newest installed version. With none installed, it returns `nil`, so a plugin can keep working without its binary.

With a `subdir` spec, rex_pack also checks out the root `VERSION` when `bin` is set.

## Publishing a binary

See [CONTRIBUTING.md](../../CONTRIBUTING.md).
