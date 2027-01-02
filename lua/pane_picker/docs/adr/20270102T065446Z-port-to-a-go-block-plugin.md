# Port pane_picker to a Go block plugin, in stages

## Status

Accepted

## Context

The picker is Lua that builds an fzf command line, plus shell that fzf calls back for every key. Much of its ADR history is about fzf: key handling that differs between versions, refreshes that block input, and folds rendered outside the tool.

Rex Server 1.1.0 previews run block plugins: a process that Rex starts from `rex.plugin`, talks to over two pipes, and gives a terminal to draw on. Rex calls the protocol experimental and does not document it. [GoRex's notes](https://github.com/TheLazyLemur/gorex/blob/main/docs/specs/rex-parity/plugin-protocol.md) record it from 1.1.0-preview.2.

The repository can already ship a binary. See [Download plugin binaries from GitHub Releases](../../../rex_bin_pack/docs/adr/20261231T125647Z-download-plugin-binaries-from-github-releases.md). The release workflow fails until `cmd/` holds a command.

## Decision

Write the picker as a block plugin in Go, in `cmd/pane_picker`, and move to it in stages:

1. The handshake: answer `hello`, `ping`, and `shutdown`, and offer no block yet.
2. A block with a terminal UI that lists the panes.
3. The keys, folds, jumps, and filter the picker has today.
4. `init.lua` declares the plugin when it gets `opts.bin` and Rex runs block plugins.

The Lua and fzf picker stays as it is until stage 4, and stays the fallback after it.

For the protocol:

- `internal/blockplugin` holds the protocol, apart from the picker, so another plugin can use it.
- The plugin speaks API revision 77, recorded from Rex 1.1.0-preview.5. Its `hello` carries `api_revision` and `api_min_revision`. The plugin answers with the lower of Rex's revision and its own, and says `bye` when Rex's minimum is above its own.
- A line that is not JSON and a message of an unknown type are skipped, as Rex skips them.
- The version in `welcome` comes from the build information, so the release workflow needs no linker flag for it.
- The code uses the standard library only.
- Tests replay lines recorded from Rex, so they run without it.

## Alternatives

- A Go program with its own terminal UI, run in a pane. Works on Rex 1.0, but it is one more program in a terminal, and Rex knows nothing about it.
- Keep fzf and move the shell that it calls back into a Go command. The smallest change, but the key handling stays tied to fzf.
- A Lua module plugin, `rex.plugin{ module = ... }`. Needs no binary, but a callback may compute for one second only, and all blocks of a plugin share one Lua state.
- Port everything in one change. The release workflow would stay broken until it is done, and the review would be large.

## Consequences

- The Go picker needs a Rex 1.1.0 preview or newer. Rex 1.0 users keep the fzf picker.
- The protocol may change while Rex calls it experimental. A new revision means recording it again.
- CI installs Rex 1.0, which runs no block plugins. The handshake with a real Rex is checked by hand against a preview.
- Contributors to the picker need Go 1.25 or newer.
