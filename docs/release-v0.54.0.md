## Container and stack backups (needs panel 6.95.0)
A container's screen and a stack's screen have a **Backups** button. It shows only for **an administrator on a full (not read-only) phone**, as backups are for administrators in the web panel.
- **The list:** its backups, newest first, with their sizes. A note shows when the backup place (a share or a disk) can't be reached.
- **Back up now:** saves its folders and volumes into the backup place set on the web's Backups page. You choose whether it stops while it is copied (on by default, so a database is saved in one piece). It is followed until done, and then says the size.
- **Put back:** first you type the container's or stack's name. What is there now is moved aside on the server, not deleted. If putting it back fails, everything goes back as it was.
- **Schedule:** says whether this one is backed up by itself (panel 6.94.0), when, and how many are kept. If the last scheduled backup failed, it says why.
- **Stays on the web:** deleting a backup, and changing the schedule.

Code: `lib/cbackups.dart` (`CBackup`, `CBackupOverview`, `CBackupSchedule`, `CBackupResult`, `CBackupJob`), `lib/cbackups_page.dart`, API calls in `lib/api.dart`, `Capabilities.containerBackups`, and the Backups buttons in `lib/containers_page.dart` and `lib/stacks_page.dart`. Tests: `test/cbackups_test.dart`, with 9 answers recorded from the panel's own code (`*_695`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
