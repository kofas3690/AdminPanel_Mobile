# AdminPanel Mobile 0.65.0

## Uptime (needs panel 7.9.42)
The web panel's Uptime monitors (7.9.41) are on the phone, under **More, Uptime**.

**The list:**
- How many monitors are up, down, failing and paused.
- For each monitor: whether it is up, its uptime over 24 hours, its last response time and its last checks as a bar (green up, red down). Down and failing monitors come first.

**A monitor's screen:**
- Its last check and why it failed, and since when it is up or failing.
- Its uptime over 24 hours, 7 days and 30 days, its average response time, and its certificate's days left (for a website).
- Its last 60 checks, and its response time over 1 hour to 30 days, with failed stretches in red.
- **Check now** and **Pause** or **Resume**, for an administrator on a full phone. Each asks first. Adding, editing and removing monitors stay on the web.

**Notifications:** a monitor that goes down, or a website's certificate that expires soon, opens that monitor's screen.

With an older panel there is no Uptime item.

## Under the hood
- `lib/uptime.dart`: `Monitor`, `Beat`, `UptimeList`, `UptimeHistory` (its `segments` break the line at gaps), `pctWords`, `msWords`, `isUptimeEvent`.
- `lib/uptime_page.dart`: `UptimePage`, `MonitorPage`, `BeatsBar`, `UptimePainter`.
- `lib/api.dart`: `uptime`, `uptimeOne`, `uptimeHistory`, `uptimePause`, `uptimeCheck` (Idempotency-Key).
- Capability `uptimeManage` (`uptime_manage`); the screen shows only with `features.uptime`.
- Test `test/uptime_test.dart` with 5 fixtures recorded from the panel.
