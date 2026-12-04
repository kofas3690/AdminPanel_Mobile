## Copy to another server (needs panel 7.0.0)
**Backups** has a new row, **Copy to another server**. It shows only for **an administrator on a full (not read-only) phone**, as the copy (panel 6.99.0) is for administrators in the web panel. An alert that a copy failed opens this screen.
- **The state:** copied, the last copy failed (and why, in plain words), no good copy for two days, or a copy runs now; and when the last good copy was.
- **Copy now:** sends the finished backups that are not there yet, after a confirmation. It is followed line by line until it ends, and then says what was sent.
- **Where to:** the user, server, port and folder there, the hour of the daily copy (or that it is off), whether copies there are removed with their backup, a speed limit, and the other server's key fingerprint.
- **Last copies:** the last ten, newest first: when, what was sent and removed there, how long it took, who started it (or the daily copy), and why one failed.
- **Stays on the web:** setting it up (the server, trusting its key, the key line for the other server, the hour), and turning it on or off. The phone never receives the key.

Code: `lib/offsite.dart` (`OffsiteOverview`, `OffsiteCopy`, `OffsiteJob`), `lib/offsite_page.dart`, API calls in `lib/api.dart`, `Capabilities.offsite`, the row in `lib/backups_page.dart` and the alert in `lib/dashboard_page.dart`. Tests: `test/offsite_test.dart`, with 9 answers recorded from the panel's own code (`*_700`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
