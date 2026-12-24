# The 7.4.119 release still has a supported Debian 11 ARM64 package set.
ARG BASE=local/unifi-protect:5.1.33

# Build against the same glibc as the ARM64 media services, not Ubuntu's.
FROM arm64v8/debian:11 AS media-compiler
# The old bullseye-security index references removed -dev packages. Use
# the signed main archive for build headers without downgrading runtime libc.
RUN printf 'deb http://deb.debian.org/debian bullseye main\n' > /etc/apt/sources.list && \
    apt-get update -o APT::Update::Error-Mode=any && \
    apt-get install -y --no-install-recommends gcc && \
    cd /tmp && apt-get download libc6-dev linux-libc-dev && \
    dpkg-deb -x libc6-dev_*.deb / && dpkg-deb -x linux-libc-dev_*.deb /

FROM media-compiler AS media-lock
COPY deploy/ubv-nfs.c /src/ubv-nfs.c
RUN cc -std=c11 -Wall -Wextra -Werror -O2 -fPIC -shared -Wl,-z,relro,-z,now,-z,defs \
    -o /ubv-nfs.so /src/ubv-nfs.c -ldl

FROM ${BASE}
ARG DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
# Only install files explicitly present in the release manifest.
RUN --network=none --mount=type=bind,source=deploy/protect-7.4.119.lock,target=/packages.lock \
    --mount=type=bind,source=firmware/cache/7.4.119,target=/packages \
    packages=() && \
    while read -r sha name url; do \
      file=/packages/$name.deb; \
      echo "$sha  $file" | sha256sum -c - || exit 1; \
      packages+=("$file"); \
    done < /packages.lock && \
    printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d && \
    apt-get -y --no-install-recommends --no-remove -o Dpkg::Options::=--force-confold install "${packages[@]}" && \
    printf '#!/bin/sh\nexit 0\n' > /usr/sbin/policy-rc.d && \
    test "$(dpkg-query -W -f='${Version}' unifi-protect)" = 7.4.119 && \
    test -z "$(dpkg --audit)" && \
    systemctl enable unifi-protect unifi-user-assets ds ms msr msp mst
# Core assumes appliance NIC names; match only the UNVR-4 RJ45 profile.
# Keep the real link, MAC and internet checks (and leave the absent SFP alone).
# The recording filesystem can be a child mount. Mirror the recorder's choice
# of path for the local storage adapters, not the /srv logs/config volume.
RUN --network=none python3 - <<'PY'
from pathlib import Path

def replace(path, old, new, expected=1):
    file = Path(path)
    data = file.read_text()
    if data.count(old) != expected:
        raise SystemExit(f'Unexpected {path}; review host integration before upgrading')
    file.write_text(data.replace(old, new))

core = '/usr/share/unifi-core/app/'
port = 'RJ45_GbE("enp0s1",{portIdx:1,primary:true,wan:true})'
replace(core + 'service.js', port, port.replace('enp0s1', 'end0'))
video = '/srv/unifi-protect/video'
replace(core + 'mockStorageAPIClient.js', 'df -B1 /srv', 'df -B1 ' + video)
for path, count in [('/usr/bin/ustorage', 2), ('/sbin/mdadm', 3)]:
    replace(path, ' /srv | awk', ' ' + video + ' | awk', count)

# Synology maps all writes to admin. Its video subtree cannot be chowned
# to local IDs. Require real recorder access in place of the recursive chown;
# leave repair enabled for local exports and all other directories.
replace('/usr/share/unifi-protect/app/hooks/pre-start', '    queue_permission_repair "$dir"', '''    if [[ "$dir" == /srv/unifi-protect/video ]] && findmnt -rn -M "$dir" -t nfs4 >/dev/null; then
      for account in ms unifi-protect; do
        setpriv --reuid="$account" --regid="$GROUP" --init-groups -- test -w "$dir" || return 1
        setpriv --reuid="$account" --regid="$GROUP" --init-groups -- test -x "$dir" || return 1
      done
    else
      queue_permission_repair "$dir"
    fi''')
PY
RUN bash -n /usr/share/unifi-protect/app/hooks/pre-start && \
    node24 --check /usr/share/unifi-core/app/service.js && \
    node24 --check /usr/share/unifi-core/app/mockStorageAPIClient.js
# One drop-in for each service, not a system-wide preload. Only the two
# unprivileged media binaries need write-capable NFS playback handles.
COPY --from=media-lock /ubv-nfs.so /usr/local/lib/ubv-nfs.so
COPY deploy/ubv-nfs.conf /etc/systemd/system/msp.service.d/ubv-nfs.conf
COPY deploy/ubv-nfs.conf /etc/systemd/system/msr.service.d/ubv-nfs.conf
LABEL org.opencontainers.image.version="7.4.119"
