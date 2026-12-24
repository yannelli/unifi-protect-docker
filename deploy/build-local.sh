#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -d files/etc/apt ]] || { echo 'Stage the pinned upstream files first; see docs/setup.md.' >&2; exit 1; }
file=firmware/cache/unvr.bin
mkdir -p firmware/cache
if [[ ! -f $file ]]; then
    curl -fLSs --proto '=https' --retry 4 -C - -o "$file.part" \
        https://fw-download.ubnt.com/data/unifi-nvr/976a-UNVR-5.1.33-84c520f3-fb97-41e0-be2b-b0f89c46c7b8.bin
    mv "$file.part" "$file"
fi
# local.Dockerfile checks the vendor SHA-256 before unpacking the image.
sudo docker build -f local.Dockerfile -t local/unifi-protect:5.1.33 .
