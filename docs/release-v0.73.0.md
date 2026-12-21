# AdminPanel Mobile 0.73.0

## A new look, part 1
The app gets the look from the approved mockup: light by day and dark by night, following the phone's setting (or your choice in More).

- **Colours:** purple is the main colour, with teal and an ember orange beside it. The dark theme is near-black charcoal; the light theme is a soft off-white.
- **Glass:** cards are see-through with a light edge, over three soft coloured lights behind every page (purple, teal and ember in the dark theme; lilac, mint and peach in the light one).
- **Floating bar:** the bottom bar is a dark frosted pill that floats above the bottom of the screen, in both themes.
- **Home:**
  - the server's logo on a small tile beside its name, with its system and how long it has been up;
  - a big **health ring** with the score in the middle and a word for how things are (the same words and colours the old banner used), and **Why 92? See what lowers it**, which opens the health score screen;
  - **CPU, Memory and Disk** as three small gauges side by side (each opens the graphs, when the panel keeps them); a gauge turns red when it is nearly full.

Works with any panel. The server list and the Performance gauge get the new look in the next part.

## Under the hood
- `lib/ui.dart`: the new palettes, `Glow`, `appBackground` (the lights are plain gradients, drawn once), glass cards in the theme, `glassFill`, `glassEdge`, and `FloatingNavBar` (the only blur in the app, so slower phones stay smooth).
- `lib/home_look.dart`: `HealthHero`, `HeroRingPainter`, `GlowButton`, `GaugeTile` and `LogoTile`.
- `lib/dashboard_page.dart`: the new header, ring and gauges, and the floating bar.
- Test `test/home_look_test.dart`.
