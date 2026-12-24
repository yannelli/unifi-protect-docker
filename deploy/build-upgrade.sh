#!/bin/bash
# Install the official Debian 11 ARM64 application release on the local UNVR base.
set -euo pipefail
cd "$(dirname "$0")/.."
version=7.4.119
dir=firmware/cache/$version
mkdir -p "$dir"
while read -r sha package url; do
  file="$dir/$package.deb"
  if ! test -f "$file"; then
    curl -fsSL --retry 3 -C - -o "$file.part" "$url"
    echo "$sha  $file.part" | sha256sum -c -
    mv "$file.part" "$file"
  fi
  echo "$sha  $file" | sha256sum -c -
  [[ $(dpkg-deb -f "$file" Package) == "$package" ]]
  dpkg-deb -f "$file" Package Version Architecture Depends
done < "deploy/protect-$version.lock"
if [[ ${1:-} == --fetch-only ]]; then exit 0; fi
sudo docker build --progress plain -f upgrade.Dockerfile -t "local/unifi-protect:5.1.33-$version-nfs2" .
