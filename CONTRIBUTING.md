# Contributing to Protect in Docker

For compatibility reports include the commit or release, host architecture, kernel, Docker and Compose versions, UniFi OS version, local or NFS profile and first failed check. Use synthetic examples. For sensitive reports see [Security](SECURITY.md).

| Location | Purpose |
| --- | --- |
| `local.Dockerfile`, `upgrade.Dockerfile`, `console.Dockerfile` | OS 5 base, application upgrade and OS 6 upgrade-only builds |
| `deploy/build-*.sh`, `deploy/*.lock` | Local build inputs and package verification |
| `compose.*.yaml`, `deploy/*.slice`, `deploy/*.mount`, `deploy/unvr-ingress.*` | Container, storage and host policy |
| `deploy/ubv-nfs*`, `deploy/console-integration.py` | NFS playback and pinned console integration |
| `deploy/check*`, `docs/testing.md` | Opt-in recorder checks |
| `check.sh`, `tests/` | Offline checks for contributors and CI |

Before opening a pull request, run `sh check.sh` and add a regression test for changed behavior. State which checks you ran and which you could not. Never claim that source checks prove recording or recovery.

Keep the source distribution free of upstream files, vendor payloads, generated images, local identifiers, private settings and footage. Do not remove hash, mount, ownership or database checks. Do not add privileged mode, host device mounts, public listeners, automatic updates or operations on real disks. Use only isolated disposable test systems. See [Notices](NOTICE.md).
