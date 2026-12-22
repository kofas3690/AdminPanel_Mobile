# AdminPanel Mobile 0.75.9

## Home on a tablet
- **The health ring sits beside everything else.** On a tablet, or a phone turned sideways, the ring is on the left, with the CPU, memory and disk dials and the tiles beside it. The top of Home now shows without scrolling. Before, the ring took the whole width above everything, and the tiles were squeezed into a row beside the dials.
- **Tiles have room for their words.** A tile may take two lines before a word is cut: "Last backup succeeded", "Install, schedule restart". The two tiles of a row stay the same height. This helps on phones too.
- Narrower screens are laid out as before: the ring on top, then the dials beside the tiles (from 600 dp), or one column.

## The Performance meter
- **The line under the number no longer runs into the segments.** It sat inside the arc, which is too narrow for it. It now sits under the arc, and says which reading it is and from when: "In use at 13:00, the moment touched", or "the latest reading".

## Under the hood
- `lib/home_look.dart`: `HomeTop` picks the layout by the room it is given; `lib/dashboard_page.dart` uses it.
- `lib/ui.dart`: `StatTile` takes two lines. `lib/performance_page.dart`: `gaugeCaption()`.
- `test/home_top_test.dart`: the three layouts, and the real ring, dials and tiles on a tablet in both themes at 1.0x and 1.3x text, without overflow.
