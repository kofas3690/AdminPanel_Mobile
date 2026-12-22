# AdminPanel Mobile 0.74.1

## Liquid glass
The glass is now clear, like the liquid glass of iOS, instead of frosted:

- **The bottom bar** is almost clear: only a light blur, with the colours under it made a little stronger, so the page is still visible through it. A bright rim catches the light at its top left and bottom right, as on iOS, with a faint line just inside the top edge.
- **The chosen tab** is a small glass bubble of its own.
- **Words on the bar** follow the theme (light on the dark theme, dark on the light one) and have a soft halo, so they stay readable over whatever scrolls under the bar.
- **Cards** are a little clearer too.

Not copied: iOS also bends the picture at the glass's edges. That needs a custom shader in Flutter, which would cost speed on slower phones.

## Under the hood
- `lib/ui.dart`: `FloatingNavBar` (a 5 px blur composed with a saturation matrix, a clear gradient fill, `GlassRimPainter`), the bar's theme by brightness (`_navTheme`), and a clearer `glassFill`.
- `test/new_look_part2_test.dart`: the bar's words for each theme, and the rim.
