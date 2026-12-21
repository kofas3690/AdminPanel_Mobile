# AdminPanel Mobile 0.71.1

## Fixed: the app did not build since 0.69.0
`flutter analyze` found 19 errors in `lib/performance_page.dart`, in the disk and container graphs added in 0.69.0:
- Two records were unpacked in one statement (`final (a, b, c) = x, (d, e, f) = y;`), which Dart does not allow. They are now two statements.
- A container's value at the touched moment was written as `cond ? f()?[k] : g()`. Dart reads the `?[` there as the start of a second `? :`, so it is now a small method, `_ctrNow`.

The analyzer's warning about a value that can never be null is gone too.

Nothing else changes. The tests already passed: they read the panel's answers, which were right.
