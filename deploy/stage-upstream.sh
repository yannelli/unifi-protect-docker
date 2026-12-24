#!/bin/bash
# Export only the pinned files/ tree from a separately obtained checkout.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 PATH_TO_UPSTREAM_CHECKOUT" >&2; exit 2; }
source_dir=$(realpath -- "$1")
cd "$(dirname "$0")/.."
pin=94a9e1ff3c08aa42f04f80032b27c686fb243a04
if [[ -e files || -L files ]]; then
    echo 'files/ already exists. Inspect it before staging into a clean checkout.' >&2
    exit 1
fi
[[ $(git -C "$source_dir" rev-parse --verify "$pin:files") == 0036a12994bce529449870b5494e691a1e933e51 ]] || {
    echo 'Missing pinned upstream tree; see docs/setup.md.' >&2
    exit 1
}
tmp=$(mktemp -d .upstream.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
git -C "$source_dir" archive "$pin" files | tar -x -C "$tmp"
mv -T -- "$tmp/files" files
echo "Staged upstream files/ from $pin for private local builds."
