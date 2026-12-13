# AdminPanel Mobile 0.59.0

## Recreate a container from the phone (needs panel 7.9.28)
The app already showed which containers have a newer image: the **Update available** pill, the **Newer image only** filter, and a notice on the container's screen. Now you can act on it.

- **Recreate:** an administrator on a full phone has a **Recreate** button on a container's screen. It is the main button when a newer image is waiting.
- **What it does:** the same as the web panel's Recreate. The newest version of the image is downloaded, and if it is newer the container is made again from it with the same settings. If anything goes wrong, the old container is put back.
- **It asks first,** saying what will happen (a running container is unavailable for a moment; a job on a schedule is made again without being started). It then asks for your fingerprint or face if you set that up.
- **Followed live:** the screen shows the job's lines every 2 seconds until it ends. If there was no newer image, it says so: nothing was changed.
- **The new container:** a recreated container has a new id, and the screen switches to it on its own. The history goes on, as it follows the name.
- **Stacks:** a container of a stack is not recreated alone. The notice says to use the stack's **Update** on the Stacks screen.
- **Others:** operators, viewers and read-only phones see where to do it instead.

It is recorded in the panel's audit log with the phone. With an older panel, the button does not show.

Code: `RecreateJob` and `recreateStarted` in `lib/containers.dart`, `containerRecreate` and `containerJob` in `lib/api.dart`, and the button and job panel in `lib/containers_page.dart`. Tests: `test/container_recreate_test.dart`, with answers recorded from the panel's own code (the `*_7928` fixtures).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
