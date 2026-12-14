#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

while IFS= read -r name; do
  unset "$name"
done < <(git rev-parse --local-env-vars)
for t in lua/*/test/run.sh; do
  if [ -x "$t" ]; then
    "$t"
  fi
done
