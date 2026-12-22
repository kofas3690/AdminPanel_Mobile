# AdminPanel Mobile 0.76.0

## Tablet layout for the other screens
On a tablet, or a phone turned sideways, these screens used to be one long phone column. Now they use the width:

- **Performance:** the charts go two by two (CPU beside memory, disk beside load, and so on). Touching a chart still reads every chart at that moment, and double-tap still zooms in.
- **Services:** two services to a row, so twice as many fit on the screen. Tap one for its details, as before.
- **Backups:** Overview, Copy to another server, What is backed up, Left out, Backup size and Restore go two by two. The history stays full width below them, where each run has room.

On a phone nothing changes. The layout switches on the room there is (760 dp or more), not on the kind of device. An odd last card keeps half the width, so cards never jump in size from row to row.

## Under the hood
- `lib/ui.dart`: `TwoUp`, and `TwoUp.rows()` for long lists.
- `lib/performance_page.dart`, `lib/services_page.dart` (`_unitCard`), `lib/backups_page.dart` (`_section`).
- `test/two_up_test.dart`.

## Fix
- `test/home_top_test.dart` (0.75.9) had one closing bracket missing, so it did not compile and the check stopped there. The app itself was not affected.
