# Synology NFS and playback

Begin with a working [local lab](setup.md). This profile uses a **dedicated, disposable NFSv4.1 export** for one recorder. It is not a backup, replication or failover mechanism. Do not put the database or console identity on NFS.

## What stays local?

| Container path | Local profile | Synology profile |
| --- | --- | --- |
| `/data` | `/srv/unvr/data`, including PostgreSQL | Same local ext4 filesystem |
| `/persistent` | `/srv/unvr/persistent` | Same local state |
| `/srv` | `/srv/unvr/media/srv` | NFS subpath `recorder-root`, for capacity reporting |
| `/srv/{ai-feature-console,ds,ms,ulp-go,unifi-core,unifi-protect}` | Local service directories | Six local ext4 bind mounts over the empty NAS directories |
| `/srv/unifi-protect/video` | Local video directory | NFS subpath `video`, the active archive |

The recorder checks available capacity at `/srv` even when it writes under `video`. Both NFS subpaths must report the same quota. The six local mounts keep logs, credentials and service files off the NAS. The previous local `video/` is hidden by the new mount, **not synchronized**. Keep the local sparse volume mounted. Never add `/ssd1`.

## Move a disposable archive

1. Run `sudo docker compose stop`. Save a [matched cold backup](recovery.md). Keep the recorder stopped through the final copy. Do not use an export that another recorder has written to.
2. Restrict the NAS export to the lab host on a private storage network. Use a dedicated account mapping with only the access needed for this archive. Both `ms` and `unifi-protect` must be able to traverse and write `video/`. Keep real NFS locks enabled. The supplied mount is not encrypted.
3. Mount the export separately on the host using NFSv4.1. Verify the server, path, quota and filesystem with `findmnt` and `df`. In the empty export root create `video/` and **empty** directories `recorder-root/{ai-feature-console,ds,ms,ulp-go,unifi-core,unifi-protect}`. Only the recording files belong in `video/`.
4. Copy the **contents** of the stopped local `video/` into the export's `video/` with a sparse-aware copy, such as `rsync -rptS --no-owner --no-group --omit-dir-times`. Verify contents against a checksum manifest made while stopped. Unmount the temporary host mount. Do not delete the originals.
5. Edit `.env` as shown below, substituting the NAS IPv4 address and absolute export path. Keep an existing `:compose.os6.yaml` suffix **last** if the lab is already on OS 6. Never downgrade a migrated database.

```dotenv
COMPOSE_PROJECT_NAME=unvr
COMPOSE_FILE=compose.local.yaml:compose.synology.yaml
NFS_SERVER=192.0.2.20
NFS_EXPORT=/example/recorder
```

6. Review `sudo docker compose config` privately. Check the image, mount sources and both subpaths. Existing Docker volumes retain their original options: changing `.env` alone does not retarget one. Stop if any previous `unvr_synology-video` volume points elsewhere.
7. Start and verify:

```sh
sudo docker compose up -d --no-build --wait --wait-timeout 600
./deploy/check.sh
./deploy/check-nfs-locks.sh
```

Then [test a clip](testing.md). If the NAS disappears, a `hard` mount can block processes until it returns. Restore the NAS before restarting. Never remove the overlay to get past a failed mount. For a rollback, restore the matching archive, database and image together.

## Why can live view work while playback is empty?

Live video doesn't prove the recorder can open older files. Linux NFS implements `flock` through byte-range locks. A shared lock needs a readable descriptor and an exclusive lock needs a writable one. The media services can request an incompatible lock on a separate descriptor. Symptoms include blank thumbnails, failed seeks or a successful HTTP response with no timeline intervals.

[`ubv-nfs.c`](../deploy/ubv-nfs.c) requests read/write handles for eligible existing `.ubv` files on the NFS video mount. It keeps kernel locking, permissions and creation semantics. Two systemd drop-ins scope the change to `msp` and `msr`. The OS 6 overlay also loads it for Protect's own timeline reader. Review the pinned service commands again before changing versions.

## How much traffic is the NAS carrying?

Read the host’s NFS and Ethernet counters for a minute, replacing the example with the exact source in `/proc/self/mountstats`:

```sh
sudo ./deploy/measure-nas.py 192.0.2.20:/example/recorder 60
```

The command does not open recordings. Preallocated UBVs can be much larger than their written payload. Full-archive reads and repeated checksums can transfer every logical byte. Do not schedule those checks against live video or modify UBVs to reclaim space.
