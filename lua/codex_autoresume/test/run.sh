#!/bin/sh
set -eu
cd "$(dirname "$0")"
. ../report.sh

test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
CODEX_HOME=$test_dir
OSC7577_TOKEN=test-token

assert_equal() {
  if [ "$1" != "$2" ]; then
    printf 'Expected %s, got %s\n' "$2" "$1" >&2
    exit 1
  fi
}

process_info() {
  case $1 in
    50) printf '42 50 0 ?? sh\n' ;;
    42) printf '12 40 40 ttys007 /opt/bin/codex\n' ;;
  esac
}

unset REX_CODEX_LAUNCHER_PID
assert_equal "$(foreground_codex 50)" '42 ttys007 42'
assert_equal "$(REX_CODEX_LAUNCHER_PID=40 foreground_codex 50)" '42 ttys007 40'
assert_equal "$(REX_CODEX_LAUNCHER_PID=41 foreground_codex 50)" '42 ttys007 42'

process_info() {
  case $1 in
    50) printf '42 50 0 ?? codex\n' ;;
    42) printf '12 42 42 ttys007 codex\n' ;;
  esac
}

if foreground_codex 50; then
  printf 'A detached Codex must not use the parent Codex terminal\n' >&2
  exit 1
fi

launch_info() {
  printf 'Wed Dec 16 23:00:00 2026 codex\n'
}

assert_equal "$(startup_conversation 42 ttys007 first)" first
assert_equal "$(startup_conversation 42 ttys007 second)" first
assert_equal "$(startup_conversation 43 ttys007 second)" second

session_id=01234567-89ab-4def-8abc-0123456789ab
launch_info() {
  printf 'Wed Dec 16 23:00:00 2026 /opt/bin/codex resume %s\n' "$session_id"
}

assert_equal "$(startup_conversation 42 ttys008 other)" "$session_id"

date() {
  printf '123\n'
}

wire=$(resume_report 42 "$session_id")
body='pid=42:time=123:argv=Y29kZXg=,cmVzdW1l,MDEyMzQ1NjctODlhYi00ZGVmLThhYmMtMDEyMzQ1Njc4OWFi'
mac=$(printf '%s:%s' "$body" "$OSC7577_TOKEN" | shasum -a 256)
assert_equal "$wire" "$(printf '\033]7577;%s:mac=%s\007' "$body" "${mac%% *}")"
head -n 1 ../report.sh > "$test_dir/codex"
cat >> "$test_dir/codex" <<'EOF_CODEX'
echo "$*" >> "$CODEX_HOME/calls"
if [ "$MODE" = recover ] && [ "$(wc -l < "$CODEX_HOME/calls")" -gt 1 ]; then
  exit 0
fi
echo "$ERROR" >&2
exit 1
EOF_CODEX
head -n 1 ../report.sh > "$test_dir/sleep"
chmod +x "$test_dir/codex" "$test_dir/sleep"
export CODEX_HOME OSC7577_TOKEN
export PATH="$test_dir:$PATH"
export ERROR='Error: account/read failed: account/read failed: workspace routing discovery failed (code -32603)'
export MODE=recover
../bin/codex resume "$session_id" 2>"$test_dir/log"
assert_equal "$(cat "$test_dir/calls")" "resume $session_id
resume $session_id"
export MODE=fail
check_attempts() {
  expected=$1
  shift
  : > "$test_dir/calls"
  result=0
  ../bin/codex "$@" 2>"$test_dir/log" || result=$?
  assert_equal "$result" 1
  assert_equal "$(grep -c '^' "$test_dir/calls")" "$expected"
}
check_attempts 5
check_attempts 1 exec prompt
ERROR='Error: unauthorized' check_attempts 1
OSC7577_TOKEN='' check_attempts 1
zsh -f retry.zsh
printf 'Codex resume tests passed\n'
