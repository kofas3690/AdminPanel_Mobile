# AdminPanel Mobile 0.74.6

## Fix
- **Home's last row stayed under the bottom bar.** Scrolling to the end of Home, the last quick action (Health) sprang back under the bar and could not be tapped. Home left room at the end of its list only for the phone's own edge, not for the floating bar: it measured that room above the screen's frame, where the bar does not count. It now measures it inside, as Services, Alerts, Backups and More already did, so everything on Home scrolls up clear of the bar.

## Under the hood
- `lib/dashboard_page.dart`: `_overview` reads `navRoom` through a `Builder` below the `Scaffold`.
