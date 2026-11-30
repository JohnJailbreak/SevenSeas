# SevenSeas

SevenSeas is an experimental Wi-Fi-to-Wi-Fi Personal Hotspot controller for rootless jailbroken iPhones. The reference device is **iPhone 13 (iPhone14,5), iOS 17.0 build 21A329**. The repository includes the SwiftUI app, a background service, an independently implemented `misd` policy, and a diagnostic CLI.

## Build and install

Push the repository contents, including `.github/workflows/main.yml`, to GitHub. The existing macOS workflow runs the session-policy tests, builds the app and companion, signs the device binaries, and produces:

| Artifact | Use |
| --- | --- |
| **`SevenSeas.deb`** | Install this single package with Sileo on a compatible rootless jailbreak with tweak injection. It includes the app, service, CLI and `misd` policy. |
| `SevenSeas.ipa` / `SevenSeas.tipa` | App only. Live control requires the installed companion. Interface Preview is available separately under Settings. |
| `SHA256SUMS` | SHA-256 for the three artifacts. |

Every branch push builds downloadable Actions artifacts. The default branch and version tags also follow the repository's release workflow. Install one copy of the app per phone. If an existing TrollStore installation has the same bundle ID, remove that copy before installing the combined Debian package.

For a local build on macOS, install Xcode, XcodeGen, ldid and dpkg. Run `xcodegen generate`, build the Release scheme for a generic iOS device with derived data at `build/DerivedData`, then run `bash tools/package.sh`. The app deployment target is iOS 16. The live private API contract was analyzed on the iOS 17 build above. Device behavior on this build and compatibility with other OS versions remain unverified.

## Live operation

1. Join an upstream Wi-Fi network. For a Wi-Fi-only trial, switch **Cellular Data off** in iOS Settings and turn off competing hotspot-management tweaks. Configure the SSID, password and radio options through the stock Personal Hotspot settings.
2. Open SevenSeas and tap **Start Sharing**. The controller first verifies that the stock hotspot is off and that the `misd` policy can read a fresh challenge. If the service reports no acknowledgment after a fresh install, check tweak injection and restart userspace through the jailbreak when convenient.
3. Open **Status** to see the station address on `en0`, the hotspot address on `bridge100`, the upstream published by MIS and the last service decision. Use **Stop Sharing** to stop an owned session. The daemon keeps monitoring after the app is closed and applies the selected auto-disable interval.
4. Join from a second device, disable alternate uplinks on it and request an uncached resource. Verify the request at the upstream router or a server on that LAN. A green service state establishes control-plane observations. Downstream internet access, DNS, IPv6 behavior and packet-level cellular isolation still need measurement.

The backend qualifies a session only after the scoped start hook reports the current session, `en0` and `bridge100` have usable IPv4, and MIS publishes `en0` as the sole upstream. A lost station address, conflicting uplink or startup timeout triggers a shutdown attempt. If the off state cannot be verified, the service retains its ownership marker and retries. It leaves a pre-existing stock hotspot alone on start. This version requests Wi-Fi as the uplink and does not implement a packet-filter cellular kill switch or force AP/STA coexistence.

## Diagnostics

From an existing SSH session on the phone, use `/var/jb/usr/bin/sevenseasctl status` for a JSON snapshot. `start` initiates an asynchronous trial and `stop` requests shutdown. Poll `status` for the final phase. The daemon accepts those fixed operations only over a local Unix-domain socket for root and the device's mobile user. It does not open a network listener.

Static addresses, the stock disconnect branches and the evidence still required from hardware are in [the Tethera handoff](docs/research/tethera-handoff.md). The earlier [Apple binary research](docs/research/README.md) and the [read-only radio probe](docs/research/tools/README.md) remain available.

## Interface Preview

Settings → Interface Preview runs the original simulated screens. Preview includes sample clients, radio choices and counters. In live mode, the app uses the stock hotspot configuration and reports only observed interface state. The app's optional update check uses the repository that built it in GitHub Actions. Debian installations use the Releases page for combined app and companion updates.

## Credits

The interface follows [Dopamine](https://github.com/opa334/Dopamine) by Lars Fröder (opa334) and reuses its loading arc. See [NOTICE.md](NOTICE.md). The wordmark and WPA labels are rendered from Fonarto by LOCOMOTYPE. The Tethera package was used as a static interoperability reference. The source archive includes no Tethera or Apple binaries.
