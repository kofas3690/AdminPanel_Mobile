# AdminPanel Mobile 0.75.0

## Glass everywhere
The rest of the app now has the glass look, as the server list got in 0.74.5:

- **Every sheet that slides up** is frosted glass with the soft coloured lights, the bright rim along its top and its own drag handle: a service's details and log, confirmations (with fingerprint or PIN), backup runs, the Activity filters, a preset's result, a container's limits and log choices, Logs' filters, approvals, Uptime maintenance, fleet schedules, editing a server, and the connection details. 20 in all.
- **Dialogs** (such as Unpair) are nearly solid glass with the light edge and rounder corners, so their words read over anything.
- **Text boxes and chips** are glass too, with a light edge.

The screens themselves already sit on the coloured lights with glass cards. Nothing changed in what any of them do.

## Under the hood
- `lib/ui.dart`: `showAppSheet` (the same options the app's sheets used: `isScrollControlled`, `useSafeArea`, `showDragHandle`), which opens the content in a `GlassSheet`; `dialogTheme`; glass `inputDecorationTheme` and `chipTheme`.
- Every `showModalBottomSheet` in the app now goes through `showAppSheet` (19 places in 13 files); the two draggable sheets (a service, a preset's result) size themselves, so the glass wraps them exactly.
- `test/new_look_part2_test.dart`: a draggable sheet in glass, and a dialog.
