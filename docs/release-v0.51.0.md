## Stacks (needs panel 6.89.0)
**More, Stacks** shows the server's stacks: the Compose projects written in the web panel's Stacks editor. Stacks are for administrators (their files can hold passwords), so the entry appears only for **an administrator on a full (not read-only) phone**.
- **The list:** each stack with its logo, whether it runs (*Running*, *2 of 3 running*, *Not deployed*), its services, how many newer images it has, whether it is updated automatically (panel 6.88.0) or its last automatic update was rolled back, and its Quick VPN addresses.
- **One stack:**
  - **Deploy**, **Update** (the newest images, then the containers they belong to are made again) and **Take down** (its volumes and folders stay). Each asks first, with what will happen, and then follows the job on the server until it is done or failed, showing its last lines.
  - **Open over the VPN** for its ports on the Quick VPN (panel 6.87.0): open with https or http, or copy.
  - **Its containers**, each opening its own screen (details, log, start and stop as before), and the services in its file.
  - **Its log**, all services together, each line with its service, followed every 3 seconds.
- **Not on the phone:** writing, changing and deleting a stack, and its file: those stay on the web panel (Services, Compose).
- **Alerts:** the container alerts of panel 6.84.0 (unhealthy, restarting, out of memory...) and the automatic updates of 6.88.0 now have the containers icon, and open the Containers screen.

Code: `lib/stacks.dart` (`StackList`, `StackRow`, `StackLog`, `newerStackLines`, `StackJob`, `isContainerEvent`), `lib/stacks_page.dart`, API calls in `lib/api.dart`, `Capabilities.stacksView` and `.stackActions`, `lib/dashboard_page.dart`, `lib/notifications_page.dart`. Tests: `test/stacks_test.dart`, with 5 answers recorded from the panel's own code (`*_689`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
