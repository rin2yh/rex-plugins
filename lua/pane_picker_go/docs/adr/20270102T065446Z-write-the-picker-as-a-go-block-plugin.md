# Write the picker as a Go block plugin, in stages

## Status

Accepted

## Context

[pane_picker](../../../pane_picker) is Lua that builds an fzf command line, plus shell that fzf calls back for every key. Much of its ADR history is about fzf: key handling that differs between versions, refreshes that block input, and folds rendered outside the tool.

Rex Server 1.1.0 previews run block plugins: a process that Rex starts from `rex.plugin`, talks to over two pipes, and gives a terminal to draw on. Rex calls the protocol experimental and does not document it. [GoRex's notes](https://github.com/TheLazyLemur/gorex/blob/main/docs/specs/rex-parity/plugin-protocol.md) record it from 1.1.0-preview.2.

The repository can already ship a binary. See [Download plugin binaries from GitHub Releases](../../../rex_bin_pack/docs/adr/20261231T125647Z-download-plugin-binaries-from-github-releases.md). The release workflow fails until `cmd/` holds a command.

## Decision

Add a second plugin, `pane_picker_go`: the picker as a block plugin in Go, in `cmd/pane_picker_go`. It is built in stages:

1. The handshake: answer `hello`, `ping`, and `shutdown`, and offer no block yet.
2. A block with a terminal UI that lists the panes.
3. The keys, folds, jumps, and filter the picker has today.
4. `lua/pane_picker_go/init.lua` declares the plugin and the action that opens it.

`pane_picker` is not changed and not replaced. It runs on Rex 1.0 with fzf, and `pane_picker_go` needs a Rex that runs block plugins, so a user picks one. Neither falls back to the other.

For the protocol:

- `internal/blockplugin` holds the protocol, apart from the picker, so another plugin can use it.
- The plugin speaks API revision 77, recorded from Rex 1.1.0-preview.5. Its `hello` carries `api_revision` and `api_min_revision`. The plugin answers with the lower of Rex's revision and its own, and says `bye` when Rex's minimum is above its own.
- A line that is not JSON and a message of an unknown type are skipped, as Rex skips them.
- The version in `welcome` comes from the build information, so the release workflow needs no linker flag for it.
- The code uses the standard library only.
- Tests replay lines recorded from Rex, so they run without it.

For the block, from stage 2:

- The creator is `com.github.rin2yh.pane-picker-go` and its flavor `panes`. Rex takes lowercase letters, digits, and dashes in a name, so the underscores of the plugin's name become dashes.
- The block has a terminal UI. After `terminal.open` the plugin connects to the data socket, sends `0x01` and the token, and writes escape sequences. Rex sends frames of a kind byte, a length, and a payload. The plugin reads input (1) and resize (2) and skips the other kinds, which on revision 77 are watched (3) and the caller of an input (4).
- When the UI ends, the plugin says `data.closed` with the bytes it wrote and `done`, and Rex closes the block. `stopped` means Rex closed the stream first.
- The plugin reads sessions, windows, and blocks with `rex api call`, using the `rex` in `REX_BIN_DIR` or on `PATH`. The calls are `session.list`, `session.view`, and `block.method`, the ones the Lua picker makes through `rex.call`. A fetch runs apart from the keys, so the list stays responsive.
- The block keeps no state. `block.snapshot` writes nothing, and a restored block lists the panes anew.
- Widths count wide characters as two columns from a short table of ranges, not from a library.

For the keys, from stage 3:

- The default keys, the rows, and their colors are those of the fzf picker, so a user of either picker finds the other familiar.
- A key made of one character typed twice, such as `gg`, runs on the second press. Any other key in between starts over.
- The filter takes words and keeps the panes whose session, tab, title, state, and detail together hold every word, ignoring case. fzf matched fuzzily. Folds are open while a filter is set, so a match is never hidden.
- `enter` calls `session.focus_block`, then `session.select` on the client that made the block, which `block.create` names. A block that Rex restored has no client, so only the focus moves.
- An error from Rex shows in the footer until the next key, and the picker stays open.

For the setup, from stage 4:

- `setup` calls `rex.plugin` with the binary in `opts.bin` and defines the `pane_picker_go` action, which opens a layer with the plugin's flavor. Running the action again closes the picker: it closes every block of the plugin's creator that `session.view` lists, so the Lua side keeps no list of its blocks.
- `setup` raises an error without `opts.bin` or without `rex.plugin`. rex_pack logs it and loads the other plugins. Nothing falls back to fzf, so a Go picker that cannot start is seen.
- The default keys live in `init.lua`, which merges `opts.keys` into them and rejects an unknown action. The merged table goes to the plugin as its settings. Rex sends settings in `hello`, so a change takes effect when the plugin starts again. Arrows and `ctrl-c` always work.
- The action passes `ctx.client_id` in the block's options, and the plugin prefers it to the caller in `block.create`. The caller is whoever made the block, which for a key press in the app was not observed.
- The footer and the help drawer are built from the keys, in the fzf picker's wording. A footer wider than the block shrinks to the help key, and the drawer takes the hints it hid.
- Rex starts the plugin without `REX_BIN_DIR` and with the server's `PATH`, so the plugin finds `rex` there. A server whose `PATH` lacks `rex` shows the error in the footer.

## Alternatives

- A Go program with its own terminal UI, run in a pane. Works on Rex 1.0, but it is one more program in a terminal, and Rex knows nothing about it.
- Keep fzf and move the shell that it calls back into a Go command. The smallest change, but the key handling stays tied to fzf.
- A Lua module plugin, `rex.plugin{ module = ... }`. Needs no binary, but a callback may compute for one second only, and all blocks of a plugin share one Lua state.
- Speak Rex's control protocol over its socket for the pane data. No process per call, but it is a second undocumented protocol to follow. A call through the CLI takes about 10 ms.
- Change `pane_picker` itself to open the Go block when it gets a binary, with fzf as the fallback. One name for users, but one plugin with two pickers that differ in small ways, and a failure of the Go side hides behind the fallback.
- Write everything in one change. The release workflow would stay broken until it is done, and the review would be large.

## Consequences

- The Go picker needs a Rex 1.1.0 preview or newer. Rex 1.0 users keep the fzf picker.
- The protocol may change while Rex calls it experimental. A new revision means recording it again.
- CI installs Rex 1.0, which runs no block plugins. The handshake with a real Rex is checked by hand against a preview.
- Contributors to the picker need Go 1.25 or newer.
