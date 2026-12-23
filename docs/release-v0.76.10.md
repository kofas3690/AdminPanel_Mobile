# AdminPanel Mobile 0.76.10

## Fix: the new test's three cases are separate tests
With 0.76.9 the first case passes: an alert opens the service's sheet. But the test then drew its next two screens in the same app, and the sheet from the first case was still open on top. So "a service that is gone: nothing opens" saw that leftover sheet.

- The three cases (the sheet opens, a service that is gone, opened from the tab) are now separate tests, each starting clean.
- No change to the app.
