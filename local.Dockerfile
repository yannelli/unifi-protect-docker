# ARM64 stable-only build, UNVR 5.1.33. Use the matched Ubiquiti packages
# from the verified firmware, not whatever happens to be in the live apt feed.
FROM debian:trixie-slim AS firmware
RUN apt-get update && apt-get install -y --no-install-recommends squashfs-tools dpkg-repack
WORKDIR /bundle
RUN --mount=type=bind,source=firmware/cache/unvr.bin,target=/unvr.bin \
    set -eu; \
    echo 'b170e97f9b7a703947380aed1108221e70ab18074b986906aca9df10891ca1e0  /unvr.bin' | sha256sum -c -; \
    unsquashfs -no-progress -o 15241827 -d /fw /unvr.bin; \
    cp /fw/usr/lib/version .; \
    export DPKG_DEB_COMPRESSOR_TYPE=gzip DPKG_DEB_COMPRESSOR_LEVEL=1; \
    for pkg in ubnt-archive-keyring unifi-core ubnt-tools ulp-go unifi-assets-unvr unifi-directory \
        uos uos-agent uos-discovery-client node20 node24 unifi-email-templates-all unifi-protect \
        ai-feature-console ai-feature-controller ds ms msr msp mst msf ubnt-opencv4-libs unifi-rclone; do \
        dpkg-repack --root=/fw --arch=arm64 "$pkg"; \
    done; \
    rm -rf /fw

FROM arm64v8/debian:11 AS base
ARG DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
COPY files/etc/apt /etc/apt/
RUN --mount=type=cache,target=/var/lib/apt/lists \
    --mount=type=cache,target=/var/cache/apt \
    apt-get update -o APT::Update::Error-Mode=any && \
    apt-get install -y --no-install-recommends ca-certificates && \
    sed -i 's/http:/https:/g' /etc/apt/sources.list && \
    apt-get update -o APT::Update::Error-Mode=any && \
    apt-get install -y --no-install-recommends adduser inotify-tools curl wget mount psmisc dpkg apt \
        lsb-release sudo gnupg dirmngr mdadm iproute2 ethtool procps cron lvm2 systemd systemd-timesyncd \
        sysstat net-tools jq libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 libglib2.0-0 && \
    find /etc/systemd/system /lib/systemd/system -path '*.wants/*' \
        -not -name '*journald*' -not -name '*systemd-tmpfiles*' -not -name '*systemd-user-sessions*' -delete
RUN curl -fsSL https://nginx.org/keys/nginx_signing.key | gpg --dearmor > /usr/share/keyrings/nginx.gpg && \
    echo 'deb [signed-by=/usr/share/keyrings/nginx.gpg] https://nginx.org/packages/debian bullseye nginx' > /etc/apt/sources.list.d/nginx.list && \
    curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc | gpg --dearmor > /usr/share/keyrings/pgdg.gpg && \
    echo 'deb [signed-by=/usr/share/keyrings/pgdg.gpg] https://apt-archive.postgresql.org/pub/repos/apt/ bullseye-pgdg main' > /etc/apt/sources.list.d/postgresql.list
RUN --mount=type=cache,target=/var/lib/apt/lists \
    --mount=type=cache,target=/var/cache/apt \
    apt-get update -o APT::Update::Error-Mode=any && \
    apt-get install -y --no-install-recommends postgresql-14 postgresql-14-pgvector nginx

FROM base AS protect
COPY files/etc/systemd /etc/systemd/
COPY --from=firmware /bundle/version /usr/lib/version
RUN --mount=type=cache,target=/var/lib/apt/lists \
    --mount=type=cache,target=/var/cache/apt \
    --mount=type=bind,from=firmware,source=/bundle,target=/bundle \
    apt-get update -o APT::Update::Error-Mode=any && \
    mv /bin/systemctl /bin/systemctl.tmp && printf '#!/bin/sh\necho 0\n' >/bin/systemctl && chmod +x /bin/systemctl && \
    apt-get install -y --no-install-recommends /bundle/uos-discovery-client_*.deb && \
    mv /bin/systemctl.tmp /bin/systemctl && systemctl enable uos-discovery-client && \
    apt-get -y --no-install-recommends -o Dpkg::Options::='--force-confdef' -o Dpkg::Options::='--force-confold' install /bundle/*.deb
RUN sed -i "s|from'@ubnt/unifi-protobufs/unifi/firmware/storage/v2/api_grpc_pb.js'|from'./mockStorageAPIClient.js'|g" /usr/share/unifi-core/app/service.js && \
    grep -qF "import {StorageAPIClient}from'./mockStorageAPIClient.js';" /usr/share/unifi-core/app/service.js && \
    echo 'exit 0' > /usr/sbin/policy-rc.d && \
    mv /sbin/mdadm /sbin/mdadm.orig && mv /sbin/ubnt-tools /sbin/ubnt-tools.orig && \
    systemctl enable storage_disk dbpermissions fix_hosts init_console && \
    sed -i 's/rm -f/rm -rf/' /sbin/pg-cluster-upgrade && \
    touch /usr/bin/uled-ctrl && chmod +x /usr/bin/uled-ctrl && chown root:root /etc/sudoers.d/* && \
    printf '\nexport PGHOST=127.0.0.1\n' >> /usr/lib/ulp-go/scripts/envs.sh
COPY files/sbin /sbin/
COPY files/usr /usr/
VOLUME ["/srv", "/data", "/persistent"]
STOPSIGNAL SIGINT
CMD ["/lib/systemd/systemd"]
LABEL PROTECT_STABLE=1
