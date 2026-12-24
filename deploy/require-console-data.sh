#!/bin/bash
# This is an upgrade image, not an appliance installer. Never let the vendor's
# first-boot hooks recreate a missing or partial cluster on a mounted volume.
set -euo pipefail
[[ -s /data/uuid.txt && -L /data/postgresql && /data/postgresql -ef /data/local-db ]]
[[ $(findmnt -nr -T /data/local-db -o FSTYPE) = ext4 ]]
for cluster in main protect; do
    dir=/data/local-db/14/$cluster
    [[ -f $dir/.configured && -s $dir/data/global/pg_control && $(<"$dir/data/PG_VERSION") = 14 ]]
    [[ $(stat -c '%u:%g' "$dir/data") = "$(id -u postgres):$(id -g postgres)" ]]
    [[ /etc/postgresql/14/$cluster -ef $dir/conf ]]
    for file in postgresql.conf pg_ctl.conf pg_ident.conf start.conf pg_hba.conf; do
        [[ -s $dir/conf/$file ]]
    done
done
exec "$@"
