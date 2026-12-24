# UNVR4 / 6.1.7 is a Debian 13 userspace. Use only the selected appliance
# packages, not the kernel, host networking, disk manager or firmware updater.
FROM debian:trixie-slim AS firmware
RUN apt-get update && apt-get install -y --no-install-recommends squashfs-tools dpkg-repack
WORKDIR /bundle
RUN --mount=type=bind,source=firmware/cache/unvr-6.1.7.bin,target=/unvr.bin \
    set -eu; \
    echo 'bf85a9bb2cbb342e61c43756c031fd0f055e0348703a19572227478bcb52a036  /unvr.bin' | sha256sum -c -; \
    unsquashfs -processors 2 -no-progress -o 15778284 -d /fw /unvr.bin; \
    cp /fw/usr/lib/version .; grep -q '^UNVR4[.]al324[.]v6[.]1[.]7[.]2e6c319[.]' version; \
    # Core's postinst renames this dpkg conffile. Repack the original under \
    # the declared name so Core can disable it again in the final image. \
    mv /fw/etc/nginx/conf.d/default.conf.disabled /fw/etc/nginx/conf.d/default.conf; \
    export DPKG_DEB_COMPRESSOR_TYPE=gzip DPKG_DEB_COMPRESSOR_LEVEL=1; \
    for pkg in ubnt-archive-keyring unifi-core ubnt-tools ulp-go unifi-assets-unvr unifi-directory \
        uos uos-agent uos-discovery-client node24 unifi-email-templates-all fluent-bit \
        msf ubnt-opencv4-libs unifi-rclone nginx postgresql-14 postgresql-client-14 postgresql-14-pgvector; do \
        dpkg-repack --root=/fw --arch=arm64 "$pkg"; \
        test "$(dpkg-deb -f "${pkg}"_*_arm64.deb Package)" = "$pkg" || exit 1; \
    done; rm -rf /fw

FROM debian:trixie-slim AS compiler
RUN apt-get update && apt-get install -y --no-install-recommends gcc libc6-dev
COPY deploy/ubv-nfs.c /src/ubv-nfs.c
RUN cc -std=c11 -Wall -Wextra -Werror -O2 -fPIC -shared -Wl,-z,relro,-z,now,-z,defs \
    -o /ubv-nfs.so /src/ubv-nfs.c -ldl

FROM debian:trixie-slim AS base
ARG DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
# Reserve the service identities before Debian system accounts are created.
# These numbers own the existing local volumes. Never chown the NAS archive.
RUN groupadd -rg 997 unifi-streaming; \
    for spec in nginx:999:999 ms:998:998 unifi-directory:997:996 unifi-protect-ai:996:995 \
        ds:995:994 ulp-go:994:993 unifi-core:993:992 unifi-protect:992:991 unifi-user-assets:991:990 postgres:104:110; do \
        IFS=: read -r name uid gid <<<"$spec"; groupadd -rg "$gid" "$name"; \
        shell=/bin/false; home=/home/$name; group=$name; \
        case $name in ms|ds|unifi-protect) group=unifi-streaming;; \
            postgres) home=/var/lib/postgresql; shell=/bin/bash;; \
            nginx) home=/nonexistent; shell=/usr/sbin/nologin;; \
            unifi-directory|ulp-go|unifi-user-assets) shell=/bin/bash;; esac; \
        useradd -rM -u "$uid" -g "$group" -d "$home" -s "$shell" "$name"; \
    done; usermod -aG unifi-protect unifi-protect
RUN --mount=type=cache,id=trixie-lists,target=/var/lib/apt/lists \
    --mount=type=cache,id=trixie-cache,target=/var/cache/apt \
    apt-get update -o APT::Update::Error-Mode=any && \
    apt-get install -y --no-install-recommends ca-certificates adduser inotify-tools curl wget mount psmisc dpkg apt \
        lsb-release sudo gnupg dirmngr mdadm iproute2 ethtool procps cron lvm2 systemd systemd-timesyncd \
        sysstat net-tools jq libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 libglib2.0-0t64 && \
    find /etc/systemd/system /usr/lib/systemd/system -path '*.wants/*' \
        -not -name '*journald*' -not -name '*systemd-tmpfiles*' -not -name '*systemd-user-sessions*' -delete
COPY files/etc/systemd /etc/systemd/
COPY --from=firmware /bundle/version /usr/lib/version
RUN --mount=type=cache,id=trixie-lists,target=/var/lib/apt/lists \
    --mount=type=cache,id=trixie-cache,target=/var/cache/apt \
    --mount=type=bind,from=firmware,source=/bundle,target=/bundle \
    apt-get update -o APT::Update::Error-Mode=any && \
    apt-get -y --no-install-recommends install /bundle/postgresql-*.deb /bundle/nginx_*.deb && \
    usermod -aG ssl-cert postgres
RUN --mount=type=cache,id=trixie-lists,target=/var/lib/apt/lists \
    --mount=type=cache,id=trixie-cache,target=/var/cache/apt \
    --mount=type=bind,from=firmware,source=/bundle,target=/bundle \
    mv /usr/bin/systemctl /usr/bin/systemctl.tmp && printf '#!/bin/sh\necho 0\n' >/usr/bin/systemctl && chmod +x /usr/bin/systemctl && \
    apt-get -y --no-install-recommends install /bundle/uos-discovery-client_*.deb && \
    mv /usr/bin/systemctl.tmp /usr/bin/systemctl && systemctl enable uos-discovery-client && \
    apt-get -y --no-install-recommends -o Dpkg::Options::='--force-confdef' -o Dpkg::Options::='--force-confold' install /bundle/*.deb && \
    test ! -e /etc/nginx/conf.d/default.conf && test -s /etc/nginx/conf.d/default.conf.disabled

FROM base AS console
RUN --mount=type=cache,id=trixie-lists,target=/var/lib/apt/lists \
    --mount=type=cache,id=trixie-cache,target=/var/cache/apt \
    --mount=type=bind,source=deploy/protect-7.4.119-deb13.lock,target=/packages.lock \
    --mount=type=bind,source=firmware/cache/6.1.7/packages,target=/packages \
    packages=(); \
    while read -r sha name url; do \
        file=/packages/$name.deb; echo "$sha  $file" | sha256sum -c -; \
        test "$(dpkg-deb -f "$file" Package)" = "$name"; packages+=("$file"); \
    done </packages.lock; \
    apt-get update -o APT::Update::Error-Mode=any; \
    apt-get -y --no-install-recommends --no-remove -o Dpkg::Options::=--force-confold install "${packages[@]}"; \
    test "$(dpkg-query -W -f='${Version}' unifi-protect)" = 7.4.119; \
    test "$(dpkg-query -W -f='${Version}' unifi-core)" = 6.1.36; \
    test -z "$(dpkg --audit)"; \
    printf '#!/bin/sh\nexit 0\n' >/usr/sbin/policy-rc.d; \
    mv /usr/sbin/mdadm /usr/sbin/mdadm.orig; mv /usr/sbin/ubnt-tools /usr/sbin/ubnt-tools.orig; \
    touch /usr/bin/uled-ctrl; chmod +x /usr/bin/uled-ctrl; chown root:root /etc/sudoers.d/*; \
    systemctl enable storage_disk dbpermissions fix_hosts init_console unifi-protect unifi-user-assets ds ms msr msp mst
COPY files/sbin/ /usr/sbin/
COPY files/usr/ /usr/
# The incoming volumes already contain configured PostgreSQL 14 clusters.
# Link to the actual settings, not a build-time cluster's stock pg_hba.conf.
RUN --network=none --mount=type=bind,source=deploy/console-integration.py,target=/integrate.py \
    python3 /integrate.py; \
    bash -n /usr/share/unifi-protect/app/hooks/pre-start; \
    node24 --check /usr/share/unifi-core/app/service.js; \
    node24 --check /usr/share/unifi-core/app/mockStorageAPIClient.js; \
    printf '\nexport PGHOST=127.0.0.1\n' >> /usr/lib/ulp-go/scripts/envs.sh; \
    rm -rf /etc/postgresql/14/{main,protect} /var/lib/postgresql/14/main; \
    mkdir -p /etc/postgresql/14; \
    for cluster in main protect; do \
        ln -s /data/postgresql/14/"$cluster"/conf /etc/postgresql/14/"$cluster"; \
        systemctl enable postgresql@14-"$cluster".service; \
    done; \
    systemctl disable dbpermissions; \
    systemctl enable postgresql nginx ulp-go unifi-directory unifi-core uos-agent
COPY --from=compiler /ubv-nfs.so /usr/local/lib/ubv-nfs.so
COPY deploy/ubv-nfs.conf /etc/systemd/system/msp.service.d/ubv-nfs.conf
COPY deploy/ubv-nfs.conf /etc/systemd/system/msr.service.d/ubv-nfs.conf
COPY --chmod=0755 deploy/require-console-data.sh /usr/local/sbin/require-console-data
VOLUME ["/srv", "/data", "/persistent"]
STOPSIGNAL SIGINT
CMD ["/usr/local/sbin/require-console-data", "/lib/systemd/systemd"]
LABEL org.opencontainers.image.version="6.1.7-7.4.119"
