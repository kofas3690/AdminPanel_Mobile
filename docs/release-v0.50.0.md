## Containers: updates and the VPN (0.50.0, needs panel 6.80.0 and 6.82.0)
- **A newer image:**
  - a container whose image has a newer version shows **Update available** in the list, or **Newer image here** when it is downloaded already but not used yet;
  - a count at the top shows how many; tap it to show only those;
  - the container's page says what to do: **Recreate** it on the web panel, or **Update** its stack there. The phone does not recreate containers.
  - Needs panel 6.80.0.
- **The alert:** the panel's `image_update` alert (a container's image has a newer version) has its own icon and opens the Containers screen.
- **The VPN:**
  - a container whose port is **VPN only** (panel 6.81.0) shows *On the VPN: 10.77.0.130:3001* in the list;
  - its page has **Open over the VPN**: open it in the browser with https or http (apps differ), or copy the address;
  - the phone must be on the Quick VPN.
  - Needs panel 6.82.0.
- **Ports in words:** a port published on this server only says *this server only*.

Code: `lib/containers.dart` (`ContainerRow.update`, `.vpn`, `ContainerUpdate`, `ContainerPort.vpn`, `updateHint`, `isImageUpdateEvent`), `lib/containers_page.dart`, `lib/notifications_page.dart`, `lib/dashboard_page.dart`. Tests: 4 more in `test/containers_test.dart`, with 2 answers recorded from the panel's own code (`*_682`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
