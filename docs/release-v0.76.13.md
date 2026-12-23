# AdminPanel Mobile 0.76.13

## The disk forecast across the fleet
**Fleet overview** (More, with two or more servers) now shows which servers' disks would be full within a month at last week's rate:

- At the top: "2 servers' disks would be full within a month. Web first, in ~12 days." With one server it names just that one.
- On each such server's card: "Disk full in ~12 days", in the warning color.
- Servers further away, not filling up, or on a panel older than 7.9.91 look as before.

This needs panel 7.9.91 on each server you want covered. There is no change to the panel, and the health score is unchanged.

## Under the hood
- `diskSoon()` and `diskSoonLine()` in `lib/health.dart`.
- `test/fleet_disk_test.dart`, with a real summary from the panel (`summary_forecast_791`).
