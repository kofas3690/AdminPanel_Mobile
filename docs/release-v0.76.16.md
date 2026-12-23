# AdminPanel Mobile 0.76.16

## Recent sign-ins
Needs panel 7.9.95. **More, Safety, Where I signed in from** now also lists **Recent sign-ins**: the last 30 sign-ins to the web panel, newest first. Each shows when, from which address and browser, and whether that session is still signed in.

- A sign-in from a new address or browser, or with a recovery code, is in the warning color.
- Administrators on a full phone see another account's history when they pick that account.

## Under the hood
- `RecentSignin` and `KnownSignins.recent` in `lib/signin_known.dart` (contract section 54, feature `signin_history`).
- `test/signin_known_any_test.dart` covers it with a real answer from the panel (`signin_history_795`).
