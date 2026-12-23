# AdminPanel Mobile 0.76.9

## Fix: the new test counted the service name once too few
With 0.76.8's theme fix, the service sheet now opens in `test/services_open_test.dart`, as it does in the app. But the test expected the service's name twice (the list row and the sheet's title), and it is also in the search box, so the count came to three.

- The test now looks for the sheet's title itself, its large name.
- No change to the app.
