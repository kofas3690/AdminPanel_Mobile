# AdminPanel Mobile 0.75.1

## Glass for the screens you open
The screens you open from Home and More (Services, Updates, Containers, Logs, Backups and the rest) now match the glass look:

- **Clean slides.** Screens are see-through over the coloured lights, so while one slid over another, both showed at once. Now a screen carries the lights itself while it moves, then lets the app's own lights show through again. The motion and the back gesture are the same as before.
- **A glass back arrow.** The back arrow at the top of every screen sits in a small glass circle with a light edge, as on iOS.
- **Glass switches and menus.** The segmented buttons (theme, Logs' range, Performance's period, CSV or Text) are glass, with the chosen one in the brand colour; pop-up menus (the server list's menu) are nearly solid glass with the light edge, like dialogs.
- **No solid grey boxes.** The preset result's output, an approval's expiry note and the expired QR on Temporary access are glass boxes now.

Nothing changed in what any screen does.

## Under the hood
- `lib/ui.dart`: `GlassPageTransitions` wraps each platform's own page transition (`pageTransitionsTheme`) and paints the lights behind a screen only while it moves; `GlassBackIcon` (through `actionIconTheme`); `segmentedButtonTheme` and `popupMenuTheme`; `glassBox()` for boxes inside cards and sheets.
- `test/new_look_part2_test.dart`: a pushed screen slides in, has the glass back arrow and goes back with it; a screen carries the lights only while it moves; every platform keeps its own transition.
