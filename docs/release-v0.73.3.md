# AdminPanel Mobile 0.73.3

## The light theme, easier to read
The light theme was checked for text that is hard to read, together with the web panel's (panel 7.9.68):

- Green, amber and red text (such as "All systems healthy", a warning or a failed backup) was just under the 4.5:1 contrast text needs on the light glass. All three are a shade darker now.
- The purple "Why 92? See what lowers it" button ran to a pale purple that its white text could not be read on (3:1). The purple is deeper now, and reads at 4.5:1 or better all along.

The dark theme is unchanged.

## Under the hood
- `lib/ui.dart`: `AppColors.light` ok, warn and bad.
- `lib/home_look.dart`: `GlowButton`'s gradient.
- `test/home_look_test.dart`: the light theme's text colours and the button's gradient are checked for 4.5:1.
