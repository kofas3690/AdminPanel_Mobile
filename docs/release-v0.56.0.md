## Fedora, AlmaLinux and Rocky Linux servers (needs panel 7.3.1)
On a server where packages come from dnf, the app now says dnf instead of apt:
- **Updates screen:** "dnf is free", or which program is using dnf (dnf, dnf-automatic, PackageKit), in which terminal, holding the rpm database, and what to do.
- **Commands it suggests:** `sudo dnf install smartmontools` on the disk health screen, `sudo dnf install -y wireguard-tools` on the VPN screen.
- When GitHub is not asked on such a server, it says only dnf's version is known: from the AdminPanel dnf repository (panel 7.8.0), when that is set up.

The panel says which tool its server uses (`/capabilities`, `system.package_tool`). An older panel means apt, as before. On Debian and Ubuntu servers nothing changes.

Code: `Capabilities.packageTool`, `PanelClient.packageTool`, `AptBusy.tool`. Tests: `test/fedora_test.dart`, with 2 answers recorded from the panel's own code (`*_731`), and a line in `test/vpn_test.dart`.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
