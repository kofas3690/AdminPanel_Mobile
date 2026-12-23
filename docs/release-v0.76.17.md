# AdminPanel Mobile 0.76.17

## Choose the weekly report's parts
Needs panel 7.9.96. In **More, Weekly report**, administrators on a full phone choose which parts it has, with a chip for each: Disk, Services by memory, Alerts, Backups, Restart, Updates and Sign-ins. "What it would say now" follows the choice. Everyone else sees which parts it has.

## Under the hood
- `WeeklyReport.parts` and `partNames`; `setWeeklyReport(..., parts:)` in `lib/api.dart` (contract section 55, feature `weekly_report_parts`).
- `test/weekly_report_test.dart` covers it with a real answer from the panel (`weekly_report_parts_796`).
