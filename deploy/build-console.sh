#!/bin/bash
# Offline cache is private to this host; the firmware and packages aren't committed.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -d files/etc/systemd ]] || { echo 'Stage the pinned upstream files first; see docs/setup.md.' >&2; exit 1; }
cache=firmware/cache/6.1.7/packages
mkdir -p "$cache"
fetch() {
    local dest=$1 sha=$2 url=$3
    [[ $url == https://fw-download.ubnt.com/data/* && $sha =~ ^[a-f0-9]{64}$ ]]
    if [[ ! -f $dest ]]; then
        curl -fLSs --proto '=https' --retry 4 -C - -o "$dest.part" "$url"
        echo "$sha  $dest.part" | sha256sum -c -
        mv "$dest.part" "$dest"
    fi
    echo "$sha  $dest" | sha256sum -c -
}
fetch firmware/cache/unvr-6.1.7.bin \
    bf85a9bb2cbb342e61c43756c031fd0f055e0348703a19572227478bcb52a036 \
    https://fw-download.ubnt.com/data/unifi-nvr/2275-UNVR-6.1.7-51d5c1ff-1a2a-50ba-847a-2323a9ad5c82.bin
while read -r sha name url; do
    [[ $name =~ ^[a-z0-9-]+$ ]]
    fetch "$cache/$name.deb" "$sha" "$url"
done <deploy/protect-7.4.119-deb13.lock
sudo docker build -f console.Dockerfile -t local/unifi-protect:6.1.7-7.4.119 .
