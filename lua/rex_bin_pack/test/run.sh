#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64) arch=arm64 ;;
  *) arch=$(uname -m) ;;
esac
archive="hello_$(uname -s | tr '[:upper:]' '[:lower:]')_$arch.tar.gz"
sum() {
  if command -v sha256sum >/dev/null; then
    sha256sum "$@"
  else
    shasum -a 256 "$@"
  fi
}
release() {
  local out="$work/releases/v$1"
  mkdir -p "$out" "$work/build"
  printf '#!/bin/sh\necho %s\n' "$1" >"$work/build/hello"
  chmod +x "$work/build/hello"
  tar -C "$work/build" -czf "$out/$archive" hello
  (cd "$out" && sum "$archive" >checksums.txt)
}
checkout() {
  mkdir -p "$work/$1"
  echo "$2" >"$work/$1/VERSION"
}
release 1.2.3
release 1.10.0
release 2.0.0
echo "0000 $archive" >"$work/releases/v2.0.0/checksums.txt"
checkout released 1.2.3
checkout tampered 2.0.0
checkout unreleased 9.9.9
checkout upgraded 1.10.0
checkout dev 1.2.3
mkdir -p "$work/dev/bin"
touch "$work/dev/bin/hello"
mkdir -p "$work/unversioned"

sed "s|@REPO@|$repo|g; s|@WORK@|$work|g" "$repo/lua/rex_bin_pack/test/bin_test.lua" >"$work/test.lua"
if rex do "$work/test.lua" 2>"$work/rex.stderr"; then
  awk '
    /^warn: rex_bin_pack: tampered: hello: checksum mismatch for hello_[a-z0-9_]+\.tar\.gz; using 1\.2\.3$/ { next }
    /^warn: rex_bin_pack: unreleased: hello: download of checksums\.txt failed: .*; using 1\.2\.3$/ { next }
    /^warn: rex_bin_pack: hello: VERSION not found$/ { next }
    { print }
  ' "$work/rex.stderr" >&2
else
  status=$?
  cat "$work/rex.stderr" >&2
  exit "$status"
fi
