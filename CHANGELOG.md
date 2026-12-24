# Changelog

## 0.1.0 (2026-12-24)

First public source preview of UniFi Protect in Docker on ARM64.

- Build a 5.1.33 lab with Protect 7.4.119 and a separate 6.1.7 upgrade image for existing console data.
- Keep PostgreSQL and console state on local ext4 with optional Synology NFSv4.1 video storage.
- Adapt NFS file handles for playback and timeline lookups while retaining kernel locks.
- Check service health, indexed intervals, timeline coverage, single-frame decoding and NAS traffic separately.
- Separate upstream build inputs and site-specific settings from the distributable source. Include offline CI and recovery instructions.

No firmware or Docker images are included. A fresh public build and live camera workflow have not been validated end to end.
