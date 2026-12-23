# AdminPanel Mobile 0.76.12

## "Full in ~12 days" on Home and the home-screen widget
Needs panel 7.9.91. When the main disk would be full within a month at last week's rate, you see it without opening Free up space:

- **Home:** the Disk gauge gets a line in the warning color, such as "full in ~12 days". Tapping the gauge then opens **Free up space** instead of the graphs.
- **Home-screen widget** (Resources): under the Disk dial, "Full in 12 days" takes the place of the sizes.
- More than a month away, or not filling up: both look as before.

## Under the hood
- `Summary.diskFullDays` and `diskFullWords`, `fullInWords()` and `diskSoonDays` (30) in `lib/models.dart`. `GaugeTile.note`. `buildWidgetData` sets `rs_disk_text`, so the Android and iPhone widgets need no change.
- `test/disk_full_home_test.dart`, with a real summary from the panel (`summary_forecast_791`).
