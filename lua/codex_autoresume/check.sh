#!/bin/sh
set -eu

if [ "$#" -ne 2 ]; then
  echo "Usage: check.sh SESSION BLOCK" >&2
  exit 2
fi

if [ ! -r "$(dirname "$0")/report.sh" ]; then
  echo "Missing report.sh. Update the plugin checkout used by Codex hooks." >&2
  exit 1
fi

records=$(rex block call -s "$1" -b "$2" program_resume_records)
if ! printf '%s\n' "$records" | jq -e 'any(.records[]; .chosen == true and .trusted == true and .rule == "codex")' >/dev/null; then
  echo "No trusted Codex resume command selected. Check the hook path and approval, then submit a prompt in Codex and retry." >&2
  exit 1
fi
echo "Rex selected a trusted Codex resume command."
