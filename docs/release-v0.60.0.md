# AdminPanel Mobile 0.60.0

## A job's runs (needs panel 7.9.30)
A container that runs on a schedule (made with the web panel's Run form, When) now has a **Runs** section on its screen, below Schedule. It is the same as the web panel's Runs tab (7.9.29).

- **Each run** of the last 31 days (the newest 8 first, then **All runs**): when it began, how long it took, how many lines it wrote, and how it ended: **Ended well**, **Failed** (with its exit code, or the signal that stopped it), **Running now**, or **Not known** (the server's journal no longer has its end).
- **Tap a run** to see what it wrote: its last 500 lines, with the time of each. systemd's own lines about starting and ending it are marked `[systemd]`, and a switch hides them. The text can be selected and copied.
- **The list refreshes** when a run starts or ends while the screen is open (as **Run once now** does).
- **The notification** "The job NAME failed its last run" (panel 7.9.29) now opens that job's screen, with its runs, instead of the list of containers.

Anyone who may look at containers sees the runs. With an older panel the section does not show.

Code: `JobRun`, `JobRuns`, `RunLog` and `durationWords` in `lib/containers.dart`, `containerRuns` and `containerRunLog` in `lib/api.dart`, the new `lib/container_runs_view.dart` (the section and the run's page), and `openName` on the Containers screen. Tests: `test/container_runs_test.dart`, with answers recorded from the panel's own code (the `*_7930` fixtures).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
