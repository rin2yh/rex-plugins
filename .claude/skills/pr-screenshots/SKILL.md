---
name: pr-screenshots
description: Take before and after screenshots of a plugin's terminal UI in Rex and attach them to the pull request body. Use when a PR changes what a plugin shows (pane_picker footer, list lines, colors, key hints), when the user asks for screenshots, スクショ, or 画像 on a PR, or when filling the Screenshots section of the PR template.
---

# PR screenshots

The PR template asks for before and after screenshots of the same view.
This repository is public.
A screenshot must not show the user's own sessions, tabs, paths, or pane titles.
Build a demo session and show only that.

The steps:

1. Start a demo session.
2. Run the old and the new plugin in hidden tabs.
3. Drive both into the same state.
4. Capture each screen as HTML with `rex capture`.
5. Render the HTML to PNG with headless Chrome.
6. Attach the PNGs with `gh pr edit --attach`.

Work in the session scratchpad, written below as `$S`.
`$SKILL` is the absolute path of this skill's directory.
The steps need only Rex, `jq`, `gh`, and Google Chrome.

## 1. Build a demo session

Start every name with `demo` so the picker can filter down to it.
Each pane sets its title and sleeps.
Its line then shows a neutral title instead of a shell prompt.

```sh
sid=$(rex new demo --window demo-api --shell=none -- bash -c 'printf "\033]0;demo-api: npm run dev\007"; exec sleep 3600')
rex window new demo-web -s "$sid" --focus=false --shell=none -- bash -c 'printf "\033]0;demo-web: vite\007"; exec sleep 3600'
rex window new demo-db -s "$sid" --focus=false --shell=none -- bash -c 'printf "\033]0;demo-db: psql\007"; exec sleep 3600'
```

Add panes, folds, or states that the change needs to show.

## 2. Prepare the before and after code

- Before: `mkdir -p "$S/before" && git archive main lua/<plugin> | tar -x -C "$S/before"`
- After: the working tree, `$PWD/lua/<plugin>`

## 3. Run both versions in hidden tabs

Run the plugin's script directly, not through the installed plugin.
Each tab then uses its own copy of the code.
Pass the environment and fzf bindings that `init.lua` builds.
Read `picker_command()` in each version and copy what the change touches.

For pane_picker, write `$S/run_picker.sh`:

```sh
#!/usr/bin/env bash
export PANE_PICKER_FOOTER='Select: enter | Toggle: space | Filter: / | Refresh: r | Quit: q'
export REX_PANE_PICKER_REFRESH_DELAY=30
exec bash "$1/pane_picker.sh" --query=demo --bind=j:down --bind=k:up --bind=q:abort --bind="r:$2"
```

- `--query=demo` hides every line outside the demo session.
- Stretch any delay that makes the state short-lived. For example, a 30 second refresh delay keeps `Refreshing...` on screen.

```sh
before=$(rex window new before --focus=false --json -- "$S/run_picker.sh" "$S/before/lua/pane_picker" "$BEFORE_ACTION" | jq -r '.block_ids[0]')
after=$(rex window new after --focus=false --json -- "$S/run_picker.sh" "$PWD/lua/pane_picker" "$AFTER_ACTION" | jq -r '.block_ids[0]')
```

`$BEFORE_ACTION` and `$AFTER_ACTION` are binding strings such as `REFRESH_ACTION`.
Take each one from that version's `init.lua`.

## 4. Drive both into the same state and capture

```sh
for b in "$before" "$after"; do rex send-key -b "$b" r; done
rex capture -b "$before" --format=html >"$S/before.html"
rex capture -b "$after" --format=html >"$S/after.html"
```

Check the plain text first with `rex capture -b "$after" --trim`.
Capture right after the key press when the state is transient.

## 5. Render to PNG

```sh
mkdir -p "$S/pr"
"$SKILL/scripts/render.sh" "$S/before.html" "$S/pr/before.png"
"$SKILL/scripts/render.sh" "$S/after.html" "$S/pr/after.png"
```

The capture refers to the xterm 256-color palette, and the script fills it in.
The script also sizes the window to the terminal.
Set `CHROME` when Chrome is not in `/Applications`.
Open both PNGs with Read.
Check that they show the intended state and nothing private.

## 6. Attach to the PR body

Write the whole body in `$S/pr/body.md` following `.github/pull_request_template.md`.
Reference the images by relative path.
Write the alt text in Japanese and describe what the image shows, as earlier PRs do.

```markdown
## Screenshots

### Before

![変更前。r を押してもフッターは操作キー案内のまま変わらない](./before.png)

### After

![変更後。r を押すとフッターが Refreshing... に変わる](./after.png)
```

```sh
cd "$S/pr" && gh pr edit <number> --body-file body.md --attach ./before.png --attach ./after.png
```

`gh` uploads the files and rewrites the relative references to `user-attachments` URLs.
Confirm with `gh pr view <number> --json body -q .body`.

## 7. Clean up

```sh
rex send-key -b "$before" q
rex send-key -b "$after" q
rex session kill "$sid"
```
