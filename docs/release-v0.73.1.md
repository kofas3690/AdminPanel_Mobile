# AdminPanel Mobile 0.73.1

## Fixes to the new look
From the first look at 0.73.0 on a phone:

- **The bottom bar is glass now.** The pages stopped at a hard edge above the bar, so the last cards were cut off and the CPU gauge's "Low" was hidden. The pages of Home, Services, Alerts, Backups and More now scroll on under the bar, which is more see-through and frosts what passes under it, and each list leaves room at its end so its last item can scroll up above the bar.
- **Gauges:** a fainter glow and a slightly bigger ring. A nearly full gauge (red) glowed over its own number.

## Under the hood
- `lib/ui.dart`: `navRoom(context)`; `FloatingNavBar` more see-through (a soft top-to-bottom tint), stronger blur.
- `lib/dashboard_page.dart`: `extendBody: true`; the Home list, and those of `services_page.dart`, `notifications_page.dart`, `backups_page.dart` and `more_page.dart`, end with `navRoom` of room.
- `lib/home_look.dart`: the gauge's ring and glow.
- `test/home_look_test.dart`: one more check.
