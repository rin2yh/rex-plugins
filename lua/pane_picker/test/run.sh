#!/usr/bin/env bash
set -euo pipefail

export REX_PANE_PICKER_DIR
REX_PANE_PICKER_DIR=$(cd "$(dirname "$0")/.." && pwd)
export REX_PANE_PICKER_STATE
REX_PANE_PICKER_STATE=$(mktemp -d)
trap 'rm -rf "$REX_PANE_PICKER_STATE"' EXIT
export REX_PANE_FOLDS="$REX_PANE_PICKER_STATE/folds"
: >"$REX_PANE_FOLDS"

snapshot="$REX_PANE_PICKER_STATE/list"
{
  printf 'session\ts1\tp1\tw1\ts1\ts1\t▾ First session\n'
  printf 'tab\ts1\tp1\tw1\tw1\tw1\t  ▾ First tab\n'
  printf 'pane\ts1\tp1\tw1\tw1\tp1\t      • First pane\n'
  printf 'pane\ts1\tp2\tw1\tw1\tp2\t      • Second pane\n'
  printf 'tab\ts1\tp3\tw2\tw2\tw2\t  ▾ Second tab\n'
  printf 'pane\ts1\tp3\tw2\tw2\tp3\t      • Third pane\n'
} >"$snapshot"

render() {
  bash "$REX_PANE_PICKER_DIR/render.sh"
}

toggle() {
  bash "$REX_PANE_PICKER_DIR/render.sh" "$@" >/dev/null
}

assert_render() {
  local actual
  actual=$(render | cut -f7 | sed $'s/\033\\[[0-9;]*m//g')
  if [ "$actual" != "$2" ]; then
    printf 'FAIL: %s\nExpected:\n%s\nActual:\n%s\n' "$1" "$2" "$actual" >&2
    exit 1
  fi
}

toggle tab w1
assert_render 'Show the pane count for a folded tab' $'▾ First session\n  ▸ First tab (2 panes)\n  ▾ Second tab\n      • Third pane'
toggle session s1
assert_render 'Show the tab count for a folded session' '▸ First session (2 tabs)'
toggle session s1
toggle pane w1
assert_render 'Preserve tab folds and ignore toggles on pane rows' $'▾ First session\n  ▸ First tab (2 panes)\n  ▾ Second tab\n      • Third pane'
toggle tab w1
toggle tab w1
toggle tab w1
assert_render 'Apply every toggle to the same row' "$(cut -f7 "$snapshot")"
