#!/usr/bin/env bash
set -euo pipefail

test_dir=$(cd "$(dirname "$0")" && pwd)
rex do "$test_dir/claude_launcher_test.lua" dir="$test_dir/.."
printf 'claude_launcher tests passed\n'
