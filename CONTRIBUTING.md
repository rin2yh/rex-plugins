# Contributing

## Layout

Each plugin lives in `lua/<name>/` with its own `init.lua`, `README.md`, and, if it has tests, `test/run.sh`.

Code shared by plugins lives in `lua/rex_plugins/<name>/init.lua` and is loaded with `require("rex_plugins.<name>")`. `lua/rex_plugins/` is not a plugin.

A plugin with a binary keeps its Go command in `cmd/<name>/` and the packages it shares in `internal/`. The repository is one Go module.

## Setup

Tools are pinned in `mise.toml`. Install them and enable the git hooks:

```sh
mise install
git config core.hooksPath .githooks
```

The pre-commit hook runs:

- a check that rejects comments in Lua, shell, and Go files
- `stylua --check lua` for formatting
- `lua-language-server --check .` for lint
- `gofmt -l .` and `go vet ./...`
- every `lua/*/test/run.sh`, then `go test ./...`

Run it by hand with `.githooks/pre-commit`. The `commit-msg` hook runs Cocogitto.

For pull requests, GitHub Actions runs two jobs. The `lint` job checks source files and PR commit messages on Ubuntu 26.04. The `test` job runs the plugin tests with Rex on Ubuntu 26.04.

A pull request that changes a file under `.github/workflows/` also runs the `verify-action-pins` job. It checks that every action the workflows use is pinned in `.github/workflows/actions.lock`, with `gh actions-lock --verify`.

After adding or changing a `uses:` in a workflow, run `gh actions-lock` and commit the lockfile. Where the tool cannot run, such as a session without GitHub's GraphQL API, push the workflow change and copy the diff that the failed `verify-action-pins` job prints. Copy added entries only. A changed `commit:` on an existing entry means the tag moved, so look into it first.

The same tests run on macOS 15 after each push to `main`. They stay out of pull requests because macOS runners are often unavailable, which blocked merges. Check that run for problems that only appear on macOS, such as syntax that its Bash 3.2 does not support.

## Tests

Go tests run with `go test ./...` and need Go 1.25 or newer. They replay lines recorded from Rex, so they need no Rex.

Lua tests run on Rex's Lua through `rex do`. On macOS 15 or later, install Rex with `brew install --cask rex-app`. On Linux, follow [Installing on Linux](https://www.superlogical.com/rex/docs/linux/installation).

```sh
./lua/rex_pack/test/run.sh
```

## Comments and decisions

Do not write comments in code. Record decisions and why you made them in
`lua/<name>/docs/adr/YYYYMMDDTHHMMSSZ-title.md`.

Keep superseded decisions and rejected proposals in `lua/<name>/docs/adr/archived/`.
Use `Rejected` for proposals you never adopted and explain why.
Use `Superseded` for decisions another ADR replaced and link to that ADR.

Read only ADRs directly under `docs/adr/` by default. Check `archived/`
when you need to understand why a proposal was rejected or a decision was replaced.

Generate the UTC timestamp when you draft the ADR with `date -u +%Y%m%dT%H%M%SZ`.
Use a short, hyphenated title in the filename and the decision title in the heading.
Filenames sort by drafting time, and concurrent PRs can add ADRs without reserving a number.
Link to related ADRs by title using relative paths.
Some migrated ADRs share a timestamp and retain a two-digit prefix before the title to preserve their original order.

## Version tags

The repository uses one semantic version tag for all plugins. Tagpr opens or
updates a pull request that updates `VERSION` when a push to `main` includes
any file outside the exclusions in [the release workflow](.github/workflows/release.yml).
The exclusions cover documentation, agent files, tests, and development tooling.
The workflow builds every command under `cmd/` before it runs tagpr. If a
build fails, tagpr does not run, so no tag or release is created. Fix the
build on `main` and the workflow runs again.

After the release pull request merges, tagpr pushes the `vX.Y.Z` tag and
drafts a GitHub Release with generated release notes. The workflow then
uploads the archives and `checksums.txt` and publishes the release. Edit the
published notes on the release page.

A release stays a draft only if that upload fails. Re-run the failed `publish`
job within seven days to publish it.

To try a binary from your local clone, build it into `bin/`, which git ignores:

```sh
go build -o bin/<name> ./cmd/<name>
```

Apply the `skip-release-notes` label to development-only pull requests to omit
them from the generated release notes.

For the workflow to open its pull request, enable **Allow GitHub Actions to
create and approve pull requests** under **Settings → Actions → General**.

## Commits

Write commit messages, log messages, and test names in English. Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for commit messages, for example `fix(pane_picker): preserve watcher errors`.
