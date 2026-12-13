# AdminPanel Mobile 0.58.0

## A container's history and schedule (needs panel 7.9.27)
**History:** a container's screen has a new **History** section, like the web panel's History tab.
- **Charts:** CPU (a share of the whole server), memory (with its limit as a dashed line, if it has one) and network (in and out), with the latest values and the highest in that time.
- **Ranges:** the last hour, 6 hours, 24 hours or 7 days. The panel takes a reading once a minute and averages the longer ranges.
- **Gaps:** a break in a line means nothing was recorded then (the container or the panel was stopped). Nothing is filled in.
- The history follows the container's name, so it goes on after Recreate.

**Containers on a schedule** (made with the web panel's Run form, When):
- **On the Containers screen:** such a container shows **Waiting** between its runs (not Stopped), and "Runs every day at 03:00; next ...".
- **On its own screen:** a **Schedule** section shows when it runs, whether it is running now, its next run and how the last run ended (with the exit code when it failed). **Start** is called **Run once now**.
- **Change and End schedule:** an administrator on a full phone can **Change** it (every hour, every day at, every week on, or a systemd calendar time, as on the web) or **End schedule** (the container stays). Both ask first, and go in the panel's audit log with the phone. The server checks the time; a time it does not understand comes back in its own words.

With an older panel these sections do not show.

Code: `ContainerHistory`, `ContainerSchedule` and `ContainerScheduled` in `lib/containers.dart`, the new `lib/container_history_view.dart` (the card and its chart), and the Schedule section in `lib/containers_page.dart`. Tests: `test/container_history_test.dart`, with answers recorded from the panel's own code (the `*_7927` fixtures).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
