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
  printf '%s\n' $'session\ts1\tp1\tw1\ts1\ts1\t▸ First session (2 tabs)\t▾ First session'
  printf '%s\n' $'tab\ts1\tp1\tw1\tw1\tw1\t  ▸ First tab%09%2509 (2 panes)\t  ▾ First tab\t%09'
  printf '%s\n' $'pane\ts1\tp1\tw1\tw1\tp1\t\t      • First pane'
  printf '%s\n' $'pane\ts1\tp2\tw1\tw1\tp2\t\t      • Second pane'
  printf '%s\n' $'tab\ts1\tp3\tw2\tw2\tw2\t  ▸ Second tab (1 panes)\t  ▾ Second tab'
  printf '%s\n' $'pane\ts1\tp3\tw2\tw2\tp3\t\t      • Third pane'
} >"$snapshot"

render() {
  bash "$REX_PANE_PICKER_DIR/refresh.sh" render
}

fold() {
  bash "$REX_PANE_PICKER_DIR/refresh.sh" "$@"
}

assert_eq() {
  if [ "$3" != "$2" ]; then
    printf 'FAIL: %s\nExpected:\n%s\nActual:\n%s\n' "$1" "$2" "$3" >&2
    exit 1
  fi
}

assert_render() {
  assert_eq "$1" "$2" "$(render | cut -f7-)"
}

reload='reload-sync(bash "$REX_PANE_PICKER_DIR/refresh.sh" render)'
expanded=$(cut -f8- "$snapshot")
tab_folded=$'▾ First session\n  ▸ First tab\t%09 (2 panes)\n  ▾ Second tab\n      • Third pane'

fold toggle tab w1 >/dev/null
assert_render 'Show the pane count for a folded tab' "$tab_folded"
fold toggle session s1 >/dev/null
assert_render 'Show the tab count for a folded session' '▸ First session (2 tabs)'
fold toggle session s1 >/dev/null
fold toggle pane w1 >/dev/null
assert_render 'Preserve tab folds and ignore toggles on pane rows' "$tab_folded"
fold toggle tab w1 >/dev/null
fold toggle tab w1 >/dev/null
fold toggle tab w1 >/dev/null
assert_render 'Apply every toggle to the same row' "$expanded"

assert_eq 'Move to the tab row after closing it from a pane row' "pos(2)+$reload" "$(fold close pane w1 s1 w1 p2)"
assert_render 'Close the tab of a pane row' "$tab_folded"
fold close tab w1 >/dev/null
assert_render 'Keep a closed tab closed' "$tab_folded"
fold open tab w1 >/dev/null
assert_eq 'Stay on a row that is still shown' "pos(2)+$reload" "$(fold open tab w1 s1 w1 w1)"
assert_render 'Keep an open tab open' "$expanded"
fold open pane w1 >/dev/null
assert_render 'Ignore open on pane rows' "$expanded"
assert_eq 'Move to the session row after closing everything' "pos(1)+$reload" "$(fold close_all pane w2 s1 w2 p3)"
assert_render 'Close every session and tab' '▸ First session (2 tabs)'
fold open session s1 >/dev/null
assert_render 'Open one level at a time' $'▾ First session\n  ▸ First tab\t%09 (2 panes)\n  ▸ Second tab (1 panes)'
assert_eq 'Leave the cursor alone while filtering' "$reload" "$(FZF_QUERY=x fold open_all session s1 s1 w1 s1)"
assert_render 'Open every session and tab' "$expanded"

bash "$REX_PANE_PICKER_DIR/test/old_fzf.sh"

bash "$REX_PANE_PICKER_DIR/test/keys.sh"

bash "$REX_PANE_PICKER_DIR/test/jump.sh"
