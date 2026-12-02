## Containers (0.49.0, needs panel 6.79.0)
**More, Containers** shows the server's Docker containers, like the Containers page of the web panel:
- **The list:**
  - each container with its app's logo (Jellyfin, nginx, PostgreSQL... when the panel has the logo), whether it runs, is unhealthy or stopped, its image and its Compose project;
  - its CPU and memory, refreshed every 15 seconds while the screen is open;
  - counts of running and stopped containers (tap Stopped to show only those), and a search by name, image or project.
- **One container:**
  - since when it runs or how it ended (exit code, out of memory), its health, restart policy, ports, limits, command, storage and networks;
  - the **names** of its variables, never their values, because a value can be a password;
  - **its log**: the last 100, 300 or 1000 lines, with **Follow** (new lines every 3 seconds) and **Times**.
- **Start, Stop and Restart**, for operators and administrators on a full phone. They go through the usual confirmation sheet, then fingerprint or screen lock when that is switched on. A retry after a lost connection never acts twice.
- **Not on the phone:** new containers, removing, recreating and the console stay on the web panel.

The screen appears only when the panel has it (6.79.0 or newer, `features.containers`).

Code: `lib/containers.dart`, `lib/containers_page.dart`, the container calls in `lib/api.dart`, `Capabilities.containerActions`. Tests: `test/containers_test.dart`, with 8 answers recorded from the panel's own code (`test/fixtures/*_679.json`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
