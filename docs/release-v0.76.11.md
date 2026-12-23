# AdminPanel Mobile 0.76.11

## When the disk would be full
Needs panel 7.9.90. **Free up space** now opens with where the disk is heading:

- **Full in about 43 days**, with the date, when it has been filling up. The sentence below says how fast, such as "about 2.5 GB a day". It turns to the warning color within two weeks.
- **Not filling up**, **Emptying**, or **Where it is heading** when there are fewer than 12 hours of readings.
- A small chart of the last week, with a dashed line at full.

The alert for a disk that would be full within 3 days is unchanged. This shows the trend every day, well before that.

## Under the hood
- New `lib/disk_forecast.dart`: `DiskForecast`, `DiskForecastCard` and `DiskForecastLoader` (reusing `HistoryPainter`). `lib/api.dart`: `diskForecast()`. Feature `freespace_forecast`. A pull to refresh loads it again.
- `test/disk_forecast_test.dart`, with real answers from the panel (`freespace_forecast_790`, `freespace_forecast_steady_790`).
