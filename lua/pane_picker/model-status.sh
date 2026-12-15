#!/usr/bin/env bash
set -u

[[ -n ${REX_BLOCK:-} ]] || exit 0

input=$(cat)
report=$(jq -c '
  if .hook_event_name == "SessionEnd" then
    {}
  else
    (if .hook_event_name == "PostModelSwitch" then .to_model else .model end) as $model
    | select(($model | type) == "string" and ($model | length) > 0 and ($model | length) <= 256)
    | {model: $model} + (
        (.effort // .reasoning_effort) as $effort
        | if ($effort | type) == "string" and ($effort | length) <= 32
          then {effort: $effort} else {} end
      )
  end
' <<<"$input" 2>/dev/null) || exit 0
[[ -n $report ]] || exit 0

if [[ $report != '{}' ]] && ! jq -e 'has("effort")' <<<"$report" >/dev/null; then
  transcript=$(jq -r '.transcript_path // empty | strings' <<<"$input")
  if [[ -f $transcript ]]; then
    model=$(jq -r '.model' <<<"$report")
    effort=$(tail -c 262144 "$transcript" | jq -Rrs --arg model "$model" '
      split("\n") | reverse | map(try fromjson catch empty)
      | first(.[] | select(.type == "turn_context") | .payload)
      | select(.model == $model) | .effort | strings | select(length <= 32)
    ')
    if [[ -n $effort ]]; then
      report=$(jq -c --arg effort "$effort" '. + {effort: $effort}' <<<"$report")
    fi
  fi
fi

rex --autostart=false --timeout=1s do -s "$REX_BLOCK" -b "$REX_BLOCK" pane_picker_report_model --args "$report" >/dev/null 2>&1 || true
