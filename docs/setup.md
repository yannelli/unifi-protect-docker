# Set up an empty ARM64 lab

Use a dedicated, disposable Ubuntu ARM64 host with an interface named `end0`. **Do not run these steps on an existing recorder, UniFi console, shared Docker host or production network.** Paths, unit names, container names and ports are host-wide. If `/srv/unvr` or a previous installation exists, stop here. See [recovery](recovery.md).

## 1. Check the source

For a release download, put the archive and `SHA256SUMS` in an empty directory, then run:

```sh
sha256sum -c SHA256SUMS
tar -xzf unifi-protect-docker-0.1.0.tar.gz
cd unifi-protect-docker-0.1.0
sh check.sh
```

For a Git checkout, run `sh check.sh` from the repository root. The [offline checks](testing.md) need Bash, Python 3.10+, a Linux C compiler with glibc headers and the Docker Compose v2 plugin. They don't start Docker or the recorder.

## 2. Review the host and network

- Use a **local** Docker daemon with BuildKit, private cgroup namespaces and the systemd cgroup driver. The host needs cgroup v2 with systemd IP filtering, nftables with `socket cgroupv2`, ext4, loop devices, `sudo`, Git, tar, curl, `dpkg-deb`, Python 3 and `e2fsprogs`. Use Compose with volume subpath support for NFS.
- Keep the host behind an independent firewall. Isolate the test LAN from other clients and the internet. The recorder shares host networking for camera discovery. Existing web, discovery or database listeners can conflict. Local processes can reach the console's loopback PostgreSQL ports 5432 and 5433. Never give untrusted users access to this host.
- The container uses `SYS_ADMIN`, `SYS_NICE`, `DAC_READ_SEARCH` and unconfined AppArmor. It remounts its private cgroup tree writable for systemd. A container is not a strong isolation boundary here. No physical disk is passed through.
- Check space on the Docker filesystem and on the ext4 filesystem backing `/srv/unvr`. Leave room for a growing **128 GiB** sparse image, databases, backup copies and build layers. The console cannot see all host capacity limits.

```sh
uname -m                  # aarch64
ip link show end0
sudo docker info --format '{{.CgroupDriver}}-{{.CgroupVersion}}'  # systemd-2
sudo docker compose version
findmnt -T /srv
df -h /srv
```

## 3. Stage the build inputs

Review [the notice](../NOTICE.md) and the scripts before downloading anything. Only proceed if you have permission for all inputs and operations. The upstream helper files are **not** distributed here. Obtain the [upstream repository](https://github.com/dciancu/unifi-protect-unvr-docker-arm64) separately. Pass its directory to the staging script, for example:

```sh
git clone https://github.com/dciancu/unifi-protect-unvr-docker-arm64.git ../unvr-upstream
./deploy/stage-upstream.sh ../unvr-upstream
```

The script exports only `files/` from commit `94a9e1ff3c08aa42f04f80032b27c686fb243a04`. It does not copy working-tree edits, history, `.env` or caches. Review the staged scripts and units. Do not run the upstream project's build or deployment commands.

```sh
./deploy/build-local.sh
./deploy/build-upgrade.sh
```

The first command builds a 5.1.33 base from pinned UNVR4 firmware. The second installs the Debian 11 ARM64 Protect 7.4.119 packages on that base. **Do not start the intermediate image.** The scripts fetch private inputs into `firmware/cache/` and build locally with `sudo docker`. Firmware and application packages have SHA-256 checks; base image tags and distribution repositories can change. If an input is missing or a check fails, stop. Never publish the resulting images.

## 4. Allow only your lab LAN

```sh
cp .env.example .env
```

Create `deploy/lan.conf` with a `[Slice]` section and an `IPAddressAllow=` entry for each **trusted test subnet**. Replace the example below with the smallest private subnet that includes your test clients and cameras. Do not use a default route.

```ini
[Slice]
IPAddressAllow=192.0.2.0/24
```

`192.0.2.0/24` is a documentation range, not a working value. Keep `.env` and `deploy/lan.conf` private. The base slice denies other addresses except loopback, link-local, multicast and limited broadcast. The host NFS client and Docker builds are outside the slice. The project does not configure switch ports, VLANs, addresses, routes or a perimeter firewall.

## 5. Prepare once and start locally

Keep `COMPOSE_FILE=compose.local.yaml` and `COMPOSE_PROJECT_NAME=unvr`. Review `deploy/prepare-local.sh` and the host units first. The script runs as root, creates `/srv/unvr`, formats a **new sparse file**, installs a mount unit, a systemd slice with your drop-in and an nftables service, and enables them at boot. It is not a repair command.

```sh
sudo docker compose config --images  # local/unifi-protect:5.1.33-7.4.119-nfs2
sudo ./deploy/prepare-local.sh
sudo systemctl status srv-unvr-media.mount unvr.slice unvr-ingress.service
sudo nft list table inet unvr_ingress
sudo docker compose up -d --no-build --wait --wait-timeout 600
```

Stop if the host cannot enforce the slice policy, any unit failed, or the image or mount is unexpected. Do not remove the checks. The first boot can take several minutes.

## 6. Claim the console

From the isolated LAN, open `https://<lab-host>/`. Verify the local certificate against the host before entering credentials. Complete offline setup with a new local administrator. No administrator password is supplied. Disable automatic console and application updates. Never format disks, erase the console or change host networking through the UI.

Run `./deploy/check.sh`, adopt a test camera using the normal Protect workflow and [verify a recording](testing.md). For later starts use `sudo docker compose up -d --no-build`. Stop with `sudo docker compose stop` before any change to storage. Check mounts and free space before restarting. [Optional NFS](storage.md) · [OS 6 and recovery](recovery.md)
