# AdminPanel Mobile 0.57.0

## Open a container in the browser (needs panel 7.9.25)
A running container's published ports now have **Open** buttons in the app, like on the web panel's Containers page:
- **On the Containers screen:** each running container shows a small **Open PORT** button under its name. A long press shows the address.
- **On a container's screen:** a new **Open** section lists each address. Tap one to open it in the phone's browser, or use the copy button to copy it.
- **Ports on all addresses** open at the address your phone reaches the panel at.
- **VPN ports:** a port that is on the Quick VPN only opens at the VPN address, marked **(VPN)**. Your phone must be on the Quick VPN.
- **https or http:** https for container ports 443, 8443 and 9443 (not code-server's 8443), else http. The panel decides this, the same way for the web and the phone.

A port published on 127.0.0.1 only has no button, because the phone cannot reach it. With an older panel the app shows the VPN addresses as before.

Code: `OpenLink` in `lib/containers.dart`, `ContainerRow.open` and `ContainerDetail.open`, and `OpenChip` in `lib/containers_page.dart`. Tests: `test/containers_test.dart`, with an answer recorded from the panel's own code (`containers_list_7925`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
