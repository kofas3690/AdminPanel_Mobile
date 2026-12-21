# AdminPanel Mobile 0.68.0

## Maintenance windows (needs panel 7.9.50)
The web panel's maintenance windows (7.9.49) come to **More, Uptime**.

**What you see:**
- A monitor in a window shows **Maintenance** in blue, and its screen says which window and until when. It is not checked and raises no alert.
- The summary at the top counts the monitors in maintenance apart from the paused ones.
- Above the monitors, **Maintenance** lists the windows that are on now or planned: when, for which monitors, and for a weekly one, its days and time.

**What administrators can do** (on a full phone):
- **Start maintenance**, from the list or from a monitor's own screen: a name, how long (15 minutes to a day), and all monitors or the ones you choose. It starts now, after the usual confirmation.
- **End now**, on a window that is on, or **End maintenance now** on a monitor's screen. Its monitors are checked again at once. For a weekly window, only this time ends.

Planned and weekly windows are made on the web.

With an older panel there is no Maintenance section. Panel 7.9.49 already shows a monitor in a window as Paused, with the reason in its message.

## Under the hood
- `lib/uptime.dart`: `UptimeMaintInfo` on each monitor (`inMaintenance`, the status word and the blue tone), `UptimeWindow`, `UptimeWindows`, `uptimeMaintDurations`; `UptimeList.inMaintenance` and `pausedOnly`. (Named apart from `lib/maintenance.dart`, the whole-server maintenance of 6.8.0.)
- `lib/api.dart`: `uptimeMaintenance`, `uptimeMaintStart`, `uptimeMaintEnd` (with Idempotency-Key).
- `lib/uptime_page.dart`: the Maintenance section, `startMaintenance` and `endMaintenance` with the start sheet, and the button on a monitor's screen. Shown with `features.uptime_maintenance`.
- Test `test/uptime_maintenance_test.dart` with 4 fixtures recorded from the panel.
