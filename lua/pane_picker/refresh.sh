#!/usr/bin/env bash

restore_footer() {
  printf 'change-footer:%s\n' "$PANE_PICKER_FOOTER"
}

snapshot=$(mktemp "$REX_PANE_PICKER_STATE/list.XXXXXX") || {
  restore_footer
  exit 1
}

rex do "$REX_PANE_PICKER_DIR/list.lua" >"$snapshot" &
worker=$!
trap 'kill "$worker" 2>/dev/null; rm -f "$snapshot"; exit 143' TERM INT HUP
sleep "${REX_PANE_PICKER_REFRESH_DELAY:-0.2}"
wait "$worker"
worker_status=$?
trap - TERM INT HUP

if [ "$worker_status" -eq 0 ]; then
  printf 'execute-silent(mv "$REX_PANE_PICKER_STATE/%s" "$REX_PANE_PICKER_STATE/list")+reload-sync(bash "$REX_PANE_PICKER_DIR/render.sh")+change-footer:%s\n' \
    "${snapshot##*/}" "$PANE_PICKER_FOOTER"
else
  rm -f "$snapshot"
  restore_footer
fi
