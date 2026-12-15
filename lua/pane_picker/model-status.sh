#!/usr/bin/env bash
set -u

[[ -n ${REX_BLOCK:-} ]] || exit 0

args=$(jq -c '
  if .hook_event_name == "SessionEnd" then
    {}
  else
    (if .hook_event_name == "PostModelSwitch" then .to_model else .model end)
    | select(type == "string" and length > 0 and length <= 256)
    | {model: .}
  end
' 2>/dev/null) || exit 0
[[ -n $args ]] || exit 0
rex --autostart=false --timeout=1s do -s "$REX_BLOCK" -b "$REX_BLOCK" pane_picker_report_model --args "$args" >/dev/null 2>&1 || true
