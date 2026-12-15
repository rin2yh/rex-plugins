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

```sh
sid=$("$SKILL/scripts/demo-session.sh")
```

It creates a session named `demo` with three tabs whose names start with `demo`.
Each pane shows a neutral title in `~`, so no shell prompt or private path appears.
Add panes, folds, or states that the change needs to show.

## 2. Prepare the before and after code

- Before: `mkdir -p "$S/before" && git archive main lua/<plugin> | tar -x -C "$S/before"`
- After: `$PWD/lua/<plugin>`

## 3. Run both versions in hidden tabs

Run the plugin's script directly so each tab uses its own copy of the code.
Copy the environment and fzf bindings from `picker_command()` in each version's `init.lua`.
Pass `--query=demo` to hide every line outside the demo session.
Stretch any delay that makes the state short-lived.

For pane_picker, `scripts/run-pane-picker.sh` does this.
Its arguments are the plugin directory and the `r` binding.
Take `$BEFORE_ACTION` and `$AFTER_ACTION`, such as `REFRESH_ACTION`, from each `init.lua`.
When the change touches other bindings or the environment, copy the script to `$S` and edit the copy.

```sh
before=$(rex window new before --focus=false --json -- "$SKILL/scripts/run-pane-picker.sh" "$S/before/lua/pane_picker" "$BEFORE_ACTION" | jq -r '.block_ids[0]')
after=$(rex window new after --focus=false --json -- "$SKILL/scripts/run-pane-picker.sh" "$PWD/lua/pane_picker" "$AFTER_ACTION" | jq -r '.block_ids[0]')
```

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
