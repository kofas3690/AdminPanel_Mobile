# AdminPanel Mobile 0.74.4

## Home gauges, as the approved preview
The three gauges on Home (CPU, Memory, Disk) are dials again, in the new colours:

- **The dial** opens at the bottom (270 degrees), with a ring of fine dots just outside that lights up as far as the arc reaches, and a soft glow in the dark theme.
- **Each has its part's symbol** at the top of the dial: a chip for CPU, a memory stick for Memory, a drive for Disk.
- **The number** sits in the middle in a light weight, with a small % under it; the name and the sizes ("6.8 GB" over "of 7.3 GB") are under the dial.
- **Colours:** CPU purple, Memory teal, Disk ember, each running from a deeper to a lighter shade; red when 90% or more; grey when the panel could not read it.

Tap a gauge for the graphs, as before.

## Under the hood
- `lib/home_look.dart`: `GaugePart`, `GaugeTile` (now with `part` in place of `color`, and `colorsFor`), `DialArcPainter`, and `PartIconPainter` (the three symbols drawn with the preview's lines; Material has no memory-stick icon).
- `lib/dashboard_page.dart`: the three gauges name their part.
- `test/home_look_test.dart`: the colours, the dots, and the number with its %.
