![Protect in Docker, an unofficial UniFi Protect lab on ARM64](docs/assets/protect-lab.svg)

# UniFi Protect in Docker on ARM64

Run a UniFi Protect recorder on a dedicated ARM64 Linux host. Adopt a test camera, record a short clip and play it back in the UniFi OS console. Start with local storage or move video to a Synology NFS share while keeping PostgreSQL on the host.

[Download v0.1.0](https://github.com/yannelli/unifi-protect-docker/releases/tag/v0.1.0) · [Setup](docs/setup.md) · [NFS and playback](docs/storage.md) · [Upgrades and recovery](docs/recovery.md) · [Tests](docs/testing.md) · [Changelog](CHANGELOG.md)

**Experimental and unofficial.** This is an independent lab, not a supported UNVR or a replacement for a security recorder. It uses host networking, elevated container capabilities and host systemd units. Use an isolated test network, a dedicated machine and disposable footage. Never expose it to the internet or depend on it for the only copy of a recording.

**Source only.** No firmware, UniFi software, Docker images, credentials or recordings are included. The build needs separately obtained inputs, including the `files/` tree from [dciancu’s ARM64 UNVR project](https://github.com/dciancu/unifi-protect-unvr-docker-arm64). Read [the software and trademark notice](NOTICE.md) first. Only build if authorized.

## Can UniFi Protect run without a UNVR in this lab?

Yes, on the original ARM64 test host. Protect and the media services run natively inside a Linux container. The console uses the host’s real `end0` Ethernet interface. Its disk model, RAID and SMART data are simulated. There is no hardware redundancy.

| Profile | UniFi OS | Protect | When to use it |
| --- | --- | --- | --- |
| Local | 5.1.33 | 7.4.119 | Start an empty lab on a sparse 128 GiB ext4 volume |
| Synology | 5.1.33 | 7.4.119 | Move recordings to a dedicated NFSv4.1 export |
| OS 6 | 6.1.7 | 7.4.119 | Upgrade a copy of a configured console with both PostgreSQL 14 clusters |

**6.1.7 is not an installer.** It checks for an existing identity, database configuration and storage layout before starting systemd. Do not point it at empty directories.

## What do I need?

- A dedicated ARM64 Ubuntu host with `end0`, systemd, cgroup v2, nftables and an ext4 filesystem for `/srv/unvr`.
- Docker Engine with the systemd cgroup driver, BuildKit and Compose v2. The original lab used Engine 29.1.3 and Compose 2.40.3.
- Space for private build inputs, Docker layers, recordings and separate cold backups. A sparse file does **not** reserve free space.
- A camera you control and an isolated LAN. An NFS server is optional. Docker Desktop, x86 emulation and physical disk management are outside this preview.

## How do I try it?

Start with the offline source checks. They don’t need root, an active Docker daemon, a camera or any vendor downloads.

```sh
git clone https://github.com/yannelli/unifi-protect-docker.git
cd unifi-protect-docker
sh check.sh
```

Then follow [setup](docs/setup.md) to stage the upstream files, choose the allowed LAN, build the local images and start the recorder. Don’t run the upstream Compose project alongside this one. A second checkout on the same host is **not** a separate lab.

## How do I know it’s recording?

Open `https://<lab-host>/` from the isolated LAN. Complete local setup, disable automatic updates and adopt a disposable test camera. Check live view, record a short event, then seek into it after it ends.

```sh
./deploy/check.sh             # services, database, storage writes and portal
./deploy/check-recording.sh   # indexed intervals around two minutes ago
```

A healthy container is not proof of playback. The [test guide](docs/testing.md) separates interval lookup, timeline metadata, frame decoding and actual browser playback. For an empty timeline on NFS, see [how Protect locks recordings](docs/storage.md#why-can-live-view-work-while-playback-is-empty).

## Where does the video go?

Locally, recordings live under `/srv/unvr/media/srv/unifi-protect/video`. The Synology overlay mounts only the active video archive and a directory of empty mount points from the NAS. Both databases, console identity and service data stay local. Back up all of them **together with the video while the recorder is stopped**. [Recovery procedure](docs/recovery.md)

Looking for file shares rather than camera recordings? See [UniFi Drive in Docker on x86-64](https://github.com/yannelli/unifi-drive-docker).

Independent project by [yannelli](https://github.com/yannelli). Not affiliated with, endorsed by or supported by Ubiquiti. [MIT license](LICENSE) · [Notices](NOTICE.md) · [Contributing](CONTRIBUTING.md) · [Report a security issue](SECURITY.md)
