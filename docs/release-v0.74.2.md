# AdminPanel Mobile 0.74.2

## Fix
- **The chosen tab's glass bubble was cut off** on the first and last tabs (Home and More): it reached the bottom bar's round ends, and the curve clipped it. The tabs now sit 10 px in from the ends, so the bubble always shows whole.

## Under the hood
- `lib/ui.dart`: `navInset`; `FloatingNavBar` pads the tabs by it.
- `test/home_look_test.dart`: the tabs keep clear of the pill's ends.
