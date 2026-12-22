# AdminPanel Mobile 0.74.0

## A new look, part 2
The rest of the approved mockup:

- **Servers** (tap the server's name at the top of Home):
  - each server shows its own logo (the icon you chose for it when the panel sends none), its system and address, a status pill, and a small ring with its health score, coloured as the score's word (Good, Fair, Poor);
  - the server on screen is outlined in purple and marked **THIS ONE**;
  - with more than one server, counts at the top: how many, how many are healthy, and how many need a look.
- **Performance:** a big segmented gauge above the charts with the latest reading of CPU, memory or disk (memory when another chart is chosen), or the reading at the moment you touch on a chart. It turns amber or red past the panel's own alert levels, and the lowest, average and highest of the range sit under it. The charts stay as they were.
- **Alerts:** grouped under **Today** and **Earlier**, each group in one glass card.

The logo and score of each server are learned while the app checks the servers, and kept only while the app runs. Works with any panel; a panel without logos (before 6.63.0) shows the server's icon.

## Under the hood
- `lib/servers.dart`: `scores`, `systems` and `logos`, filled while checking (the logo asked for once a session).
- `lib/home_look.dart`: `MiniRing`, `SegmentGauge` and `SegmentGaugePainter`.
- `lib/servers_page.dart`: the new rows and the counts.
- `lib/performance_page.dart`: `_gauge`.
- `lib/notifications_page.dart`: `alertGroups` and `_item`.
- Test `test/new_look_part2_test.dart`.
