#!/usr/bin/env bash

snapshot=$(mktemp "$REX_PANE_PICKER_STATE/list.XXXXXX") || exit 1

rex do "$REX_PANE_PICKER_DIR/list.lua" >"$snapshot" &
worker=$!
sleep "${REX_PANE_PICKER_REFRESH_DELAY:-0.2}"
wait "$worker"
worker_status=$?

if [ "$worker_status" -eq 0 ]; then
  printf 'reload-sync(snapshot="$REX_PANE_PICKER_STATE/%s"; cat "$snapshot"; rm -f "$snapshot")+change-footer(%s)\n' \
    "${snapshot##*/}" "$PANE_PICKER_FOOTER"
else
  rm -f "$snapshot"
  printf 'change-footer(%s)\n' "$PANE_PICKER_FOOTER"
fi
