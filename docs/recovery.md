# Cold backups, OS 6 and recovery

## What belongs in a backup?

Stop the recorder with `sudo docker compose stop` and confirm `sudo docker compose ps -a` shows it stopped. Verify that `/srv/unvr/media` is the expected loop-mounted ext4 filesystem. Keep a private, timestamped set on separate storage:

- `/srv/unvr/data` and `/srv/unvr/persistent`, including the console identity, credentials and both PostgreSQL clusters.
- `/srv/unvr/media/srv`, preserving numeric owners, permissions, ACLs, sparse files and symlinks. Keep `/data/postgresql -> local-db` as a **relative symlink** inside the container.
- For NFS, a stopped copy or snapshot of the corresponding NAS `video/` and export layout. The old local video directory is not the live archive.
- Your `.env`, LAN drop-in, mount settings, source revision, exact local image IDs and a private way to restore those images.

Check the backup and recording manifest before changing anything. A metadata-only backup cannot restore footage. Keep credentials and backup manifests off GitHub. Do not run two recorders against one database, identity or archive.

## Can I install 6.1.7 directly?

No. `console.Dockerfile` builds a new Debian 13 image with UniFi OS 6.1.7, Core 6.1.36, PostgreSQL 14.25 and Protect 7.4.119. It expects an identity and two already configured PostgreSQL 14 clusters, `main` and `protect`, with matching owners on local ext4. The [entrypoint](../deploy/require-console-data.sh) checks these before systemd starts. Never bypass it or use the Debian 11 package lock for this image.

### Rehearse an upgrade

Use a **different isolated machine with disposable copies** of the lab and recordings. Keep the copy disconnected from the original cameras and NAS export. Missing footage can cause the copied recording index to be pruned. Do not promote a test database back to the real recorder.

1. Keep the original verified cold set unchanged. Follow the [input instructions](setup.md#3-stage-the-build-inputs) on the lab copy, then run `./deploy/build-console.sh` if authorized.
2. Append `:compose.os6.yaml` to `COMPOSE_FILE` in the copy's `.env`. For a Synology copy the full order is `compose.local.yaml:compose.synology.yaml:compose.os6.yaml`. Use a separate test export, not the original. Check all mounts and settings privately with `sudo docker compose config`.
3. Confirm `sudo docker compose config --images` prints `local/unifi-protect:6.1.7-7.4.119`. Start with `sudo docker compose up -d --no-build --wait --wait-timeout 600` and run [the lab checks](testing.md).
4. If preflight or any verification fails, stop. Investigate the copy, not the original. Do not change cluster ownership to make the test pass.

## How do I roll back?

Stop the recorder. Save the current local state and matching footage separately before restoring anything. Return **all** local trees, NAS video, original storage profile and previous image from the same verified stopped backup. Check owners, modes, symlinks, the recording manifest, mount paths and image IDs before starting. Use `sudo docker compose up -d --no-build` and repeat the recording and playback checks.

Rollback returns the timeline to the backup point. Changing an image tag, dropping the NFS overlay or starting the intermediate 5.1.33 image against migrated data is not a rollback.

## Retire the lab

After verifying the offline backup, run `sudo docker compose down` from the configured checkout **without `-v`**. Confirm the container is gone before disabling any network controls. Check that nothing else uses the mount or units, then disable the lab's `srv-unvr-media.mount`, `unvr-ingress.service` and `unvr.slice`. Confirm the mount is gone before touching the sparse file. Remove only the unit files and drop-in installed by `deploy/prepare-local.sh`, reload systemd and remove only the lab's `inet unvr_ingress` table. Never flush the host ruleset. Treat all remaining volumes, build caches and local or NAS data as private.
