# AdminPanel Mobile 0.61.0

## Update all (needs panel 7.9.33)
When containers have a newer image, the Containers screen has a new **Update all (N)** button below the count of containers with a newer image. It is for administrators on a full phone.

**What it does:** it updates every container and stack with a newer image, one after another, the same safe way as the web panel's daily automatic update.
- **Each one is watched:** after its update, each new container is watched for a while (90 seconds, unless changed on the web).
- **Rolled back if it fails:** if it stops, restarts or turns unhealthy, the old one is put back as it was. That update is then held, and is not tried again until there is yet another version.
- **Some are skipped**, each with the reason shown:
  - a stopped container (Recreate it on its own screen);
  - a scheduled job in the middle of its run;
  - an update that was rolled back before.

**Before it starts:** it asks first, then asks for your fingerprint or face if you set that up.

**While it runs:** the screen shows it live, every 3 seconds: "Updating 2 of 5: web", a progress bar, then each result (**Updated**, **Rolled back** with why, or **Failed**), and what was skipped.
- You can leave the screen; it goes on on the server.
- The daily automatic update shows the same way while it runs, and for 30 minutes after.
- Each one updated is also a notification ("NAME was updated"), and each one rolled back is an alert, as before.

Operators and viewers see the progress but not the button. With an older panel nothing changes. It is recorded in the panel's audit log with the phone.

Code: `UpdateAllProgress` and `UpdateResult` in `lib/containers.dart`, `containerUpdateAll` and `containerUpdateAllProgress` in `lib/api.dart`, and the new `lib/update_all_view.dart`. Tests: `test/update_all_test.dart`, with answers recorded from the panel's own code (the `*_7933` fixtures).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
