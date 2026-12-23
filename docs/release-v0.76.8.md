# AdminPanel Mobile 0.76.8

## Fix: the new test for an alert opening its service
0.76.7's new test, `test/services_open_test.dart`, built the Services screen without the app's theme. The colour lookup found nothing, so the screen failed to draw in the test and the service sheet never appeared. The app itself was fine: `flutter analyze` found no issues and every other test passed.

- The test now uses the app's theme, as `main.dart` does.
- No change to the app.
