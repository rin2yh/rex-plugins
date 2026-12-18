#!/usr/bin/env bash
set -euo pipefail

test_dir=$(cd "$(dirname "$0")" && pwd)
out=$(mktemp)
trap 'rm -f "$out"' EXIT

env -u REX_BLOCK -u FZF_DEFAULT_OPTS -u FZF_DEFAULT_OPTS_FILE PATH="$test_dir/bin:$PATH" FZF_STUB_OUT="$out" PANE_PICKER_BASIC_FOOTER='Quit: q' \
  bash "$test_dir/../pane_picker.sh"

expected=$'start: transform:bash "$REX_PANE_PICKER_DIR/refresh.sh"\nrefresh: ignore\nfooter: fzf 0.72.0 drops reloads from bg-transform (fixed in 0.73.0). Refresh is off.\nQuit: q'
actual=$(cat "$out")
if [ "$actual" != "$expected" ]; then
  printf 'FAIL: %s\nExpected:\n%s\nActual:\n%s\n' 'Load with transform and turn off refresh on fzf 0.72' "$expected" "$actual" >&2
  exit 1
fi
