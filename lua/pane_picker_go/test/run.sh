#!/usr/bin/env bash
set -euo pipefail

test_dir=$(cd "$(dirname "$0")" && pwd)
rex do "$test_dir/setup_test.lua" dir="$test_dir/.."
printf 'pane_picker_go tests passed\n'
