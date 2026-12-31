#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

src="$work/src"
mkdir -p "$src/lua/hello"
cat >"$src/lua/hello/init.lua" <<EOF
return { setup = function(opts)
  local f = io.open("$work/setup.out", "w"); f:write(opts.word or "nil"); f:close()
  f = io.open("$work/bin.out", "w"); f:write(opts.bin or "nil"); f:close()
end }
EOF
echo 1.2.3 >"$src/lua/hello/VERSION"
mkdir -p "$src/lua/other"
echo 'return {}' >"$src/lua/other/init.lua"
git -C "$src" init -q
git -C "$src" config uploadpack.allowFilter true
git -C "$src" config user.name t
git -C "$src" config user.email t@t
git -C "$src" commit -q --allow-empty -m first
first=$(git -C "$src" rev-parse HEAD)
git -C "$src" add -A
git -C "$src" commit -q -m second

git -C "$src" tag v1 "$first"
git -C "$src" tag -a v2 -m v2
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
  mkdir -p "$work/$1/lua/hello"
  echo "$2" >"$work/$1/lua/hello/VERSION"
}
release 1.2.3
release 1.10.0
release 2.0.0
echo "0000 $archive" >"$work/releases/v2.0.0/checksums.txt"
checkout tampered 2.0.0
checkout unreleased 9.9.9
checkout upgraded 1.10.0
checkout dev 1.2.3
mkdir -p "$work/dev/bin"
touch "$work/dev/bin/hello"
checkout unversioned 1.2.3
rm "$work/unversioned/lua/hello/VERSION"

sed "s|@REPO@|$repo|g; s|@WORK@|$work|g; s|@FIRST@|$first|g; s|@SECOND@|$(git -C "$src" rev-parse HEAD)|g" "$repo/lua/rex_pack/test/loader_test.lua" >"$work/test.lua"
if rex do "$work/test.lua" 2>"$work/rex.stderr"; then
  awk '
    /^warn: rex_pack: none: clone failed:/ { expected = 1; next }
    /^warn: rex_pack: hello: load failed:/ { expected = 1; next }
    /^warn: rex_pack: tampered: bin hello: checksum mismatch for hello_[a-z0-9_]+\.tar\.gz; using 1\.2\.3$/ { expected = 0; next }
    /^warn: rex_pack: unreleased: bin hello: download of checksums\.txt failed: .*; using 1\.2\.3$/ { expected = 1; next }
    /^warn: rex_pack: unversioned: bin hello: lua\/hello\/VERSION not found$/ { expected = 0; next }
    /^warn: rex_pack: conflict: ignoring rev v2: the clone is already at v1$/ { expected = 0; next }
    /^warn: / { expected = 0 }
    !expected { print }
  ' "$work/rex.stderr" >&2
else
  status=$?
  cat "$work/rex.stderr" >&2
  exit "$status"
fi
