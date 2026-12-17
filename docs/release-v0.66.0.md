# AdminPanel Mobile 0.66.0

## The Dashboard on the phone (needs panel 7.9.45)
The web panel's Dashboard (7.9.43) comes to the phone's **Performance** screen.

**More to see:**
- **30 days**, next to 1 hour, 6 hours, 24 hours and 7 days. Over 30 days each point is the average of 3 hours, so a short peak looks lower than it was; zoom in to see it.
- **Network:** down and up on one chart, in bytes a second, with their averages and peak.
- **Uptime monitors:** the response time of each website, TCP port and ping monitor, with the stretches where a check failed in red, its average, and its uptime over what is shown. Chips **Network** and **Monitors** show just those.

**Reading and zooming:**
- Touch or slide across any chart: every chart shows its value at that moment, with a line across all of them (as before, now across the network and monitor charts too).
- **Double-tap a chart** to zoom all of them into a quarter of what is shown, centred where you tapped (10 minutes at the least). A bar shows the window, with **Zoom out** (twice as wide) and **Back** (to the range). A zoomed window is fetched from the panel each time and not saved for offline use.

With an older panel the screen is as before: four ranges, no zoom, no network or monitors.

## Under the hood
- `lib/history.dart`: `rx` and `tx` in every answer (`netKeys`, `dataKeys`, `hasNet`), `dashboardRanges` with `30d`, `MonitorSeries` and `MonitorSeriesList` (points `[t, ok, ms]`; `segments`, `failures`, `stat`, `uptime`), `fmtRate`, `axisLabelSpan`, `momentLabel`.
- `lib/api.dart`: `metricsHistory` takes `start` and `end`; `metricsMonitors`.
- `lib/performance_page.dart`: the zoom, the network and monitor cards; the chart painter draws a second line and failed stretches. Shown with `features.metrics_dashboard`.
- Test `test/dashboard_test.dart` with 3 fixtures recorded from the panel.
