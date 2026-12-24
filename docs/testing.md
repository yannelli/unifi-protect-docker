# Testing and limits

## Offline checks

Run `sh check.sh` on Linux with Bash, Python 3.10+, a C compiler with glibc headers and Docker Compose v2. GitHub Actions runs the same checks. They validate script syntax, compile the NFS adapter, check package manifests and render local, NFS and OS 6 Compose combinations with synthetic settings. They also check that an incomplete NFS configuration is rejected.

These checks don't start a container, use host storage, contact a camera or download vendor inputs. They cannot establish whether the firmware is still available, a new image builds or a camera records.

## What has been tried?

The original ARM64 lab used a local ext4 volume, then Synology NFSv4.1 and an upgrade to UniFi OS 6.1.7 while retaining Protect 7.4.119. Its playback work covered lock contention, timeline lookup and decoding a recorded frame. This public source tree separates out upstream files and replaces the original host settings with examples. A fresh deployment from this release has not been verified end to end.

## Checks on a disposable recorder

Use only after [setup](setup.md). These commands need access to the local Docker daemon with `sudo`. Run them manually, not in public CI. Output can contain local addresses and recording paths.

| Check | What it tells you |
| --- | --- |
| `./deploy/check.sh` | The configured image is running. Services, databases, storage, portal and host units pass basic checks. Writes small temporary files as the service users. |
| `./deploy/check-recording.sh` | The media index reports an interval for each adopted camera around two minutes ago. Pass a UTC timestamp to check a specific event. |
| `./deploy/check-nfs-locks.sh` | On NFS only, a temporary scratch file exercises shared and exclusive locks and a competing writer. Requires the default `unvr` project name. |
| `./deploy/check-playback-history.py CAMERA_IP TIMESTAMP` | The native timeline reader finds a fragment covering a particular instant in a two-minute window. |
| `./deploy/check-recorded-frame.py CAMERA_IP TIMESTAMP` | Protect returns a frame and host FFmpeg decodes it. The helper uses container tmpfs and does not print an image. Add `--channel 2` for the low stream. |

Use the IPv4 address of an adopted test camera and an ISO timestamp with timezone inside a known recorded event, for example `2026-01-15T12:00:00Z`. A camera set to record only motion may have no intervals outside events. A successful native check does **not** verify the signed-in app.

Finally, sign in locally. Check a live view, trigger a short test event, wait for it to finish, open its thumbnail, seek into the recording and verify playback after a normal stop and restart. If only NFS playback fails, check [the mount layout and lock handling](storage.md). Do not upload a clip, screenshot or unredacted log when reporting a problem.
