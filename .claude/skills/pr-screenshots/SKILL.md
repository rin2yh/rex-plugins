---
name: pr-screenshots
description: Take before and after screenshots of a plugin's terminal UI in Rex and attach them to the PR body. Use when a PR changes what a plugin shows or fills the Screenshots section of the PR template. Also use when the user asks for screenshots, スクショ, or 画像 on a PR.
---

# PR screenshots

This repository is public.
A screenshot must not show the user's own sessions, tabs, paths, or pane titles.
Build a demo session and show only that.

`$S` is the session scratchpad and `$SKILL` is this skill's directory.

## 1. Build a demo session

Start every name with `demo`.
Each pane sets a neutral title and sleeps, so no shell prompt appears.

```sh
sid=$(rex new demo --window demo-api --shell=none -- bash -c 'printf "\033]0;demo-api: npm run dev\007"; exec sleep 3600')
rex window new demo-web -s "$sid" --focus=false --shell=none -- bash -c 'printf "\033]0;demo-web: vite\007"; exec sleep 3600'
rex window new demo-db -s "$sid" --focus=false --shell=none -- bash -c 'printf "\033]0;demo-db: psql\007"; exec sleep 3600'
```

Add panes, folds, or states that the change needs to show.

## 2. Prepare the before and after code

- Before: `mkdir -p "$S/before" && git archive main lua/<plugin> | tar -x -C "$S/before"`
- After: `$PWD/lua/<plugin>`

## 3. Run both versions in hidden tabs

Run the plugin's script directly so each tab uses its own copy of the code.
Copy the environment and fzf bindings from `picker_command()` in each version's `init.lua`.
Pass `--query=demo` to hide every line outside the demo session.
Stretch any delay that makes the state short-lived.

For pane_picker, write `$S/run_picker.sh`:

```sh
#!/usr/bin/env bash
export PANE_PICKER_FOOTER='Select: enter | Toggle: space | Filter: / | Refresh: r | Quit: q'
export REX_PANE_PICKER_REFRESH_DELAY=30
exec bash "$1/pane_picker.sh" --query=demo --bind=j:down --bind=k:up --bind=q:abort --bind="r:$2"
```

```sh
before=$(rex window new before --focus=false --json -- "$S/run_picker.sh" "$S/before/lua/pane_picker" "$BEFORE_ACTION" | jq -r '.block_ids[0]')
after=$(rex window new after --focus=false --json -- "$S/run_picker.sh" "$PWD/lua/pane_picker" "$AFTER_ACTION" | jq -r '.block_ids[0]')
```

Take `$BEFORE_ACTION` and `$AFTER_ACTION`, such as `REFRESH_ACTION`, from each `init.lua`.

## 4. Drive both into the same state and capture

```sh
for b in "$before" "$after"; do rex send-key -b "$b" r; done
rex capture -b "$before" --format=html >"$S/before.html"
rex capture -b "$after" --format=html >"$S/after.html"
```

Check the plain text first with `rex capture -b "$after" --trim`.

## 5. Render to PNG

```sh
mkdir -p "$S/pr"
"$SKILL/scripts/render.sh" "$S/before.html" "$S/pr/before.png"
"$SKILL/scripts/render.sh" "$S/after.html" "$S/pr/after.png"
```

Open both PNGs with Read.
Check that they show the intended state and nothing private.

## 6. Attach to the PR body

Write the whole body in `$S/pr/body.md` following `.github/pull_request_template.md`.
Reference the images by relative path.
`gh` uploads them and rewrites the references to `user-attachments` URLs.
Write the alt text in Japanese and describe what the image shows.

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

## 7. Clean up

```sh
rex send-key -b "$before" q
rex send-key -b "$after" q
rex session kill "$sid"
```
