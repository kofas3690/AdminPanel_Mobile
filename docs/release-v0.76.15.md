# AdminPanel Mobile 0.76.15

## The weekly report on the phone
Needs panel 7.9.94. **More, Weekly report** shows when the report goes out (such as "Mondays at 08:00", or Off), which channels it uses, when it was last sent, and **what it would say now**.

- Administrators on a full phone can also switch it on or off, choose the day and hour, and **Send now**. A retry never sends it twice.
- Everyone else can read it. The web panel's Alerts page has the same settings.

## Under the hood
- New `lib/weekly_report.dart`: `WeeklyReport` and `WeeklyReportPage`. `lib/api.dart`: `weeklyReport()`, `setWeeklyReport()` and `sendWeeklyReport()` (contract section 55). Capability `weeklyReportManage`, feature `weekly_report`.
- `test/weekly_report_test.dart`, with a real answer from the panel (`weekly_report_794`).
