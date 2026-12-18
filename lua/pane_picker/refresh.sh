#!/usr/bin/env bash

position() {
  [ -z "${FZF_QUERY:-}" ] && [ -n "$2" ] || return 0
  bash "$REX_PANE_PICKER_DIR/refresh.sh" render |
    awk -F '\t' -v kind="$1" -v id="$2" '$1 == kind && $5 == id { printf "pos(%d)+", NR; exit }'
}

case "${1:-}" in
  toggle | open | close)
    case "$2" in
      session | tab) ;;
      pane) [ "$1" = close ] || exit 0 ;;
      *) exit ;;
    esac
    move=
    if [ "$2" = pane ]; then
      move=$(position tab "$3")
    fi
    awk -v op="$1" -v id="$3" '
      $0 == id { found = 1; if (op == "close") print; next }
      { print }
      END { if (!found && op != "open") print id }
    ' "$REX_PANE_FOLDS" >"$REX_PANE_FOLDS.tmp" &&
      mv "$REX_PANE_FOLDS.tmp" "$REX_PANE_FOLDS" &&
      printf '%s%s\n' "$move" 'reload-sync(bash "$REX_PANE_PICKER_DIR/refresh.sh" render)'
    exit
    ;;
  open_all | close_all)
    move=
    if [ "$1" = close_all ]; then
      move=$(position session "${4:-}")
    fi
    if [ "$1" = open_all ]; then
      : >"$REX_PANE_FOLDS.tmp"
    else
      awk -F '\t' '$1 != "pane" && !seen[$5]++ { print $5 }' "$REX_PANE_PICKER_STATE/list" >"$REX_PANE_FOLDS.tmp"
    fi &&
      mv "$REX_PANE_FOLDS.tmp" "$REX_PANE_FOLDS" &&
      printf '%s%s\n' "$move" 'reload-sync(bash "$REX_PANE_PICKER_DIR/refresh.sh" render)'
    exit
    ;;
  jump)
    [ -n "${FZF_POS:-}" ] && [ -f "$REX_PANE_PICKER_STATE/list" ] || exit 0
    rows=$(bash "$0" render) || exit 0
    rows=$(fzf --filter="${FZF_QUERY:-}" --ansi --no-sort --delimiter='\t' --with-nth=7 --accept-nth=1 <<<"$rows") || exit 0
    awk -F '\t' -v pos="$FZF_POS" -v dir="$2" '
      $1 == "session" { if (dir == "next" && NR > pos && !target) target = NR; if (dir == "prev" && NR < pos) target = NR }
      END { if (target) printf "pos(%d)", target }
    ' <<<"$rows"
    exit
    ;;
  render)
    awk -F '\t' '
      FILENAME == ARGV[1] { folded[$0] = 1; next }
      NF < 8 || ($1 != "session" && $2 in folded) || ($1 == "pane" && $4 in folded) { next }
      {
        prefix = $1 FS $2 FS $3 FS $4 FS $5 FS $6 FS
        if ($1 != "pane" && $5 in folded) {
          text = $7
          gsub(/%09/, FS, text)
          gsub(/%25/, "%", text)
        } else {
          text = substr($0, length(prefix) + length($7) + 2)
        }
        print prefix text
      }
    ' "$REX_PANE_FOLDS" "$REX_PANE_PICKER_STATE/list"
    exit
    ;;
esac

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
  printf 'execute-silent(mv "$REX_PANE_PICKER_STATE/%s" "$REX_PANE_PICKER_STATE/list")+reload-sync(bash "$REX_PANE_PICKER_DIR/refresh.sh" render)+change-footer:%s\n' \
    "${snapshot##*/}" "$PANE_PICKER_FOOTER"
else
  rm -f "$snapshot"
  restore_footer
fi
