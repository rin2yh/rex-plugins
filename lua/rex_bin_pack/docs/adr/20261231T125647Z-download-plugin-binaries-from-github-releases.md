# Download plugin binaries from GitHub Releases

## Status

Accepted

## Context

A Rex block plugin written in Go needs a compiled binary on the machine that runs the Rex server. rex_pack only fetches files with git, so there is no place to publish, install, or update one. [Fetch plugins with git from init.lua](../../../rex_pack/docs/adr/20261214T091524Z-01-fetch-plugins-with-git-from-init-lua.md) says only git is needed.

Block plugins (`rex.plugin`) exist only in the Rex Server 1.1.0 previews and are not documented. This decision covers distribution. No plugin ships a binary yet.

## Decision

Release:

- The release workflow builds every command under `cmd/` before it runs tagpr. A build that fails stops the run, so no tag and no release exist for code that does not build. A tag pushed with `GITHUB_TOKEN` does not start another workflow, so everything stays in this one.
- tagpr keeps the tag, the release title, and the release notes. `.tagpr` sets `release = draft`, the setting [tagpr's guide](https://github.com/Songmu/tagpr/blob/v1.22.1/docs/guides/immutable-releases.md) gives for immutable releases. The publish job uploads `<name>_<os>_<arch>.tar.gz` and `checksums.txt` to the draft and publishes it right away. Releases here are immutable, so files cannot be added after publishing.
- A matrix of command, OS, and architecture builds one binary per job with read-only access and passes its archive to the publish job as an artifact. A small job lists the commands first. The publish job adds `checksums.txt`, uploads, and publishes.
- Only an upload that fails after the tag leaves a draft. tagpr does not set the tag again on a new run, but the publish job is separate from the tagpr job, so re-running it reuses the tag and the archives from the first attempt. The archives are kept for seven days.
- The matrix targets are `darwin` and `linux` on `amd64` and `arm64`. The plugin runs on the Rex server's machine, and Rex supports macOS and Linux.
- The repository keeps one tag, as in [Version the repository with one tag](../../../rex_pack/docs/adr/20261214T091524Z-03-version-the-repository-with-one-tag.md).
- The workflow uses the Go on the runner. The `toolchain` line in `go.mod` selects the version, so no setup action is needed.
- A workflow runs `gh actions-lock --verify` on pull requests that change a file under `.github/workflows/`, to show an action that `actions.lock` does not pin. Only those pull requests can change the result, and the check is not required for merging. When the check fails, the job prints the changes the tool would make. The job holds a read-only token, and a person reviews those changes before committing them.

Install and load:

- The download lives in its own plugin, `rex_bin_pack`, so rex_pack still needs only git. Its name keeps `pack` to show that it installs things for other plugins.
- `ensure` takes a rex_pack spec and the plugin's checkout, and returns the path. A plugin can call it without `rex_pack.setup`.
- A spec takes a `bin` key, such as `bin = "pane_picker"`. It is not tied to one plugin. rex_pack loads `rex_bin_pack` only for specs that set it.
- The binary is optional. A plugin decides what to do without one, such as running a Lua implementation.
- `rex_bin_pack` reads the version from the root `VERSION` and the platform from `uname -sm`. It downloads `<bin>_<os>_<arch>.tar.gz` and `checksums.txt` from the `v<version>` release with `curl`, only when `~/.local/share/rex/bin/<bin>/<version>/<bin>` is missing.
- `rex_bin_pack` compares the SHA-256 with `sha256sum`, or `shasum -a 256` where that is missing, and installs nothing on a mismatch.
- The download is extracted in `.download` under `bin/<bin>/` and moved into place when it is complete.
- rex_pack adds `/VERSION` to every sparse checkout, so a `subdir` checkout has the version too. It does this for all `subdir` specs, so that checking out a repository does not depend on `bin`.
- With rex_pack, `setup` receives the absolute path as `opts.bin`. The plugin passes it to `rex.plugin`. The version in the path changes the declaration, so a config reload should restart the plugin with the new binary.
- If the binary cannot be installed, `rex_bin_pack` logs a warning and uses the newest installed version. With none installed, `opts.bin` is `nil`.
- After a new version installs, `rex_bin_pack` removes the other versions.
- When the spec is loaded from `dir`, a build in `<dir>/bin/<bin>` wins. `/bin/` is ignored by git.
- `release_url` builds the download URL and returns `nil` for sources that are not on GitHub.

## Alternatives

- Commit the binaries to the repository. Works with rex_pack as it was, but every release grows the history.
- Ask users to run `go install`. Needs Go on every machine, and the path does not change with the version.
- Keep a copy of the version in `lua/<name>/VERSION`, bumped by tagpr together with the root file. The copy always holds the same value, and every plugin with a binary would need a line in `.tagpr`.
- Build the download into rex_pack. Every user would carry the code and its requirements, and plugins loaded another way could not use it.
- Put the binary inside the clone. Mixes downloaded files with the git checkout.
- Trigger the build from the tag in a separate workflow. Needs a GitHub App token.
- Build every target in one step with a shell loop, or in a script under `scripts/`. Puts the targets and the conditions in shell, and only the workflow would run the script.
- Upload from each matrix job straight to the draft release. Needs no artifact actions, but every build job would hold write access, and a failed run leaves part of the files on the release.
- Build after tagpr sets the tag. Builds only for releases, but a build that fails leaves a tag and a draft that no re-run can finish.
- Set `release = false` and create the release with its files in one `gh release create`. No draft at any point, but the workflow would own the release notes in place of tagpr.
- Find a stuck draft from `VERSION` in a shell step, or take the tag as a `workflow_dispatch` input. Re-running the failed jobs already covers the retry.
- Let a workflow commit the regenerated `actions.lock`. Needs a token that can write workflow files.
- Keep every installed version. The directory grows with each release, and nothing reads the old ones once a newer one is installed.
- Download in the background. `rex.exec` blocks, and the plugin needs the path during `setup`.

## Consequences

- `curl`, `tar`, and `sha256sum` or `shasum` are needed for specs with `bin`. Specs without it still need only git.
- Both plugins take `run`, `exists`, `expand`, and `read_line` from `rex_plugins.util`. Shared code inside one plugin would make the other depend on it. `lua/rex_plugins/` is named after the repository, so it does not read as a plugin beside the others, and it is found through the `?/init.lua` entry already in `package.path`.
- A `subdir` checkout of `lua/rex_pack` or `lua/rex_bin_pack` alone does not include `lua/rex_plugins`. Both are loaded from the full clone in the repository README.
- A `subdir` checkout of one plugin does not include `lua/rex_bin_pack`. It is found through the clone that provides rex_pack.
- The first start after a new version waits for the download, as it does for the clone. `curl` gives up after 300 seconds.
- Without `rev`, `VERSION` on `main` names the last release, so the Lua files can be newer than the binary until the next release.
- Switching `rev` back to an older version downloads it again.
- The restart on a changed path comes from [GoRex's notes on the protocol](https://github.com/TheLazyLemur/gorex/blob/main/docs/specs/rex-parity/plugin-protocol.md), recorded on 1.1.0-preview.2. It needs checking on a real Rex once block plugins are stable.
- A release needs at least one command under `cmd/`. Without one, the build job fails on its empty matrix and tagpr does not run. The repository always ships a command, so the workflow has no path for a release with no files.
- The build runs on every push to `main` that starts the release workflow, not only for releases.
