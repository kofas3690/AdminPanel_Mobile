# AdminPanel Mobile 0.73.2

## Home, tidied
From a look at the new Home screen on a phone:

- **The health ring** is a little smaller, so Home shows more without scrolling, and the word for how things are ("All systems healthy", "2 warnings" ...) sits under the ring. Inside it, a long one ran over the ring.
- **Memory and Disk** show their sizes on two lines ("211 MB" over "of 411 MB"), so they are no longer cut off on a narrow phone, and the three gauge tiles are always the same height.

## Under the hood
- `lib/home_look.dart`: `HealthHero` (216 px ring; the word under it); `GaugeTile` (two-line caption).
- `lib/dashboard_page.dart`: the sizes on two lines; the tiles in an `IntrinsicHeight` row.
- `test/home_look_test.dart`: the word is under the ring; the two-line caption.
