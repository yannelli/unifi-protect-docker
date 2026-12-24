#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID = 0 ]] || { echo "Run with sudo" >&2; exit 1; }
[[ $(uname -m) == aarch64 && -d /sys/class/net/end0 ]] || { echo 'Expected ARM64 Linux with end0' >&2; exit 1; }
[[ $(docker info --format '{{.CgroupDriver}}-{{.CgroupVersion}}') = systemd-2 ]]
command -v nft >/dev/null
[[ -s lan.conf ]] && grep -q '^IPAddressAllow=.' lan.conf || { echo 'Set deploy/lan.conf first; see docs/setup.md' >&2; exit 1; }
for path in /srv/unvr /etc/unvr-ingress.nft /etc/systemd/system/{unvr.slice,unvr.slice.d,srv-unvr-media.mount,unvr-ingress.service}; do
    if [[ -e $path || -L $path ]]; then
        echo "Refusing to overwrite $path. Only run on an empty lab host." >&2
        exit 1
    fi
done
install -d -m 0700 /srv/unvr
mkdir -p /srv/unvr/{data,persistent,media}
image=/srv/unvr/media.ext4
if [[ ! -e $image ]]; then
    # Never format an existing file or device. Only allocate blocks as needed.
    tmp=$(mktemp /srv/unvr/media.XXXXXXXX)
    trap 'rm -f "$tmp"' EXIT
    truncate -s 128G "$tmp"
    mkfs.ext4 -q -m 1 -L unvr-test "$tmp"
    ln "$tmp" "$image"
fi
install -D -m 0644 lan.conf /etc/systemd/system/unvr.slice.d/lan.conf
install -m 0644 unvr-ingress.nft /etc/
install -m 0644 srv-unvr-media.mount unvr.slice unvr-ingress.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now unvr.slice unvr-ingress.service srv-unvr-media.mount
systemctl reload unvr-ingress.service
mountpoint -q /srv/unvr/media
mkdir -p /srv/unvr/media/srv
findmnt /srv/unvr/media
systemctl show unvr.slice -p IPAddressDeny -p IPAddressAllow -p ActiveState
