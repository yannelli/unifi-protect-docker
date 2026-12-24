# Software, trademarks and risk

This is an independent interoperability experiment by Ryan Yannelli. It is not affiliated with, sponsored, endorsed or supported by Ubiquiti Inc. UniFi, UniFi OS, UniFi Protect, UNVR, Synology and other product names identify their respective products and belong to their owners.

## Scope of the license

The [MIT license](LICENSE) applies only to the original work in this repository. It grants no rights to third-party code, software, firmware, services, assets, recordings or trademarks. No vendor binaries, prebuilt images, consoles, credentials or third-party source trees are included.

This work builds on [dciancu/unifi-protect-unvr-docker-arm64](https://github.com/dciancu/unifi-protect-unvr-docker-arm64). Its [pinned `files/` tree](https://github.com/dciancu/unifi-protect-unvr-docker-arm64/tree/94a9e1ff3c08aa42f04f80032b27c686fb243a04/files) provides appliance compatibility scripts and service units. No license was identified for that revision. It is a separate input, not redistributed or relicensed here. Obtain permission from its rights holders as needed.

## Before you build

Review [Ubiquiti’s legal terms](https://ui.com/legal), the applicable product and dependency licenses and local law. The optional local build downloads firmware and packages, extracts selected components, repacks them and adapts service startup, network and storage behavior. A public URL or verified checksum does not grant permission. Only proceed if authorized for these uses. If an input is restricted or missing, stop. No license, device or account entitlement is supplied by this project.

Keep staged upstream inputs, caches, images, recordings and console state private. Do not publish them to a registry, CI cache, release or issue. Use only a camera and network you are authorized to operate, and observe applicable privacy and recording laws.

## Operating risk

Use an isolated test host and disposable data. Powerful container capabilities, host networking, simulated storage and unsupported updates can compromise the machine or destroy recordings. RAID and disk health displays are not real. The project is provided as-is without warranty. For supported deployments consult [Ubiquiti’s documentation](https://help.ui.com/).
