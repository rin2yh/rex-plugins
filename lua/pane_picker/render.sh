#!/usr/bin/env bash

if [ "$#" -gt 0 ]; then
  case "$1" in
    session|tab)
      awk -v id="$2" '
        $0 == id { found = 1; next }
        { print }
        END { if (!found) print id }
      ' "$REX_PANE_FOLDS" >"$REX_PANE_FOLDS.tmp" &&
        mv "$REX_PANE_FOLDS.tmp" "$REX_PANE_FOLDS" &&
        printf '%s\n' 'reload-sync(bash "$REX_PANE_PICKER_DIR/render.sh")'
      ;;
  esac
  exit
fi

awk -F '\t' -v esc="$(printf '\033')" '
  FILENAME == ARGV[1] { folded[$0] = 1; next }
  NF < 7 { next }
  $1 == "tab" { tabs[$2]++ }
  $1 == "pane" { panes[$4]++ }
  {
    lines[++count] = $0
    kind[count] = $1
    session[count] = $2
    tab[count] = $4
    fold[count] = $5
  }
  END {
    for (row = 1; row <= count; row++) {
      if (kind[row] != "session" && session[row] in folded) continue
      if (kind[row] == "pane" && tab[row] in folded) continue

      line = lines[row]
      if (kind[row] != "pane" && fold[row] in folded) {
        sub(/▾ /, "▸ ", line)
        if (kind[row] == "session") {
          line = line esc "[2m (" tabs[session[row]] " tabs)" esc "[0m"
        } else {
          line = line esc "[2m (" panes[tab[row]] " panes)" esc "[0m"
        }
      }
      print line
    }
  }
' "$REX_PANE_FOLDS" "$REX_PANE_PICKER_STATE/list"
