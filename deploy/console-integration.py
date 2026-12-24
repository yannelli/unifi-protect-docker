"""Adapt the pinned UNVR4 console only. Fail if vendor code changes."""
from pathlib import Path


def replace(path, old, new, expected=1):
    file = Path(path)
    data = file.read_text()
    if data.count(old) != expected:
        raise SystemExit(f'Unexpected {path}; review host integration before upgrading')
    file.write_text(data.replace(old, new))


core = '/usr/share/unifi-core/app/'
replace(core + 'service.js',
        "import {StorageAPIClient}from'@ubnt/unifi-protobufs/unifi/firmware/storage/v2/api_grpc_pb.js'",
        "import {StorageAPIClient}from'./mockStorageAPIClient.js'")
port = 'RJ45_GbE("enp0s1",{portIdx:1,primary:true,wan:true})'
replace(core + 'service.js', port, port.replace('enp0s1', 'end0'))
video = '/srv/unifi-protect/video'
replace(core + 'mockStorageAPIClient.js', 'df -B1 /srv', 'df -B1 ' + video)
for path, count in [('/usr/bin/ustorage', 2), ('/sbin/mdadm', 3)]:
    replace(path, ' /srv | awk', ' ' + video + ' | awk', count)

# Synology maps all users to admin. Keep all local permission checks and
# test actual write and traverse access on the remote video mount.
replace('/usr/share/unifi-protect/app/hooks/pre-start', '    queue_permission_repair "$dir"', '''    if [[ "$dir" == /srv/unifi-protect/video ]] && findmnt -rn -M "$dir" -t nfs4 >/dev/null; then
      for account in ms unifi-protect; do
        setpriv --reuid="$account" --regid="$GROUP" --init-groups -- test -w "$dir" || return 1
        setpriv --reuid="$account" --regid="$GROUP" --init-groups -- test -x "$dir" || return 1
      done
    else
      queue_permission_repair "$dir"
    fi''')
