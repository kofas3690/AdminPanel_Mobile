# AdminPanel Mobile 0.74.5

## The server list in glass
The server list (tap the server's name at the top of Home) was a plain grey sheet. Now:

- **It is frosted liquid glass** over the screen behind it, with the same soft coloured lights as the pages, the bright rim along its top edge, and its own drag handle.
- **The list fades** softly under the counts at the top and the buttons at the foot, instead of being cut off by a hard line.
- **Add server** and **Manage** are rounded glass buttons.

## Under the hood
- `lib/ui.dart`: `GlassSheet` and `showGlassSheet` (a clear sheet with the glass inside), `glassButton`, `fadeEdges`.
- `lib/servers_page.dart`: the server list uses them.
- `test/new_look_part2_test.dart`: a glass sheet opens with its handle and a faded list.
