# AdminPanel Mobile 0.76.1

## Fix: the tablet layout tests measured an 800 dp screen
Flutter's test screen is 800 dp wide unless a test says otherwise, so the 808 dp test box (the widest a page gets) was squeezed to 800. The layout was right at 800 too (two to a row), but `test/two_up_test.dart` expected 808. Both tablet layout tests now give themselves a 1200 dp screen. The app itself is unchanged.
