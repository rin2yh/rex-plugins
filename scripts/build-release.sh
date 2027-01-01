#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

out=${1:-dist}
mkdir -p "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for main in cmd/*/main.go; do
  [ -f "$main" ] || continue
  name=$(basename "$(dirname "$main")")
  for target in darwin/amd64 darwin/arm64 linux/amd64 linux/arm64; do
    os=${target%/*}
    arch=${target#*/}
    CGO_ENABLED=0 GOOS=$os GOARCH=$arch go build -trimpath -ldflags='-s -w' -o "$work/$name" "./cmd/$name"
    tar -C "$work" -czf "$out/${name}_${os}_${arch}.tar.gz" "$name"
  done
done

cd "$out"
if compgen -G '*.tar.gz' >/dev/null; then
  sha256sum -- *.tar.gz >checksums.txt
fi
