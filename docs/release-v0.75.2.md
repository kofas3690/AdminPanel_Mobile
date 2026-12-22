# AdminPanel Mobile 0.75.2

## Fix the clock from the phone
Needs panel 7.9.74. Home now compares the server's clock with your phone's. When they are more than 2 minutes apart, a card says so ("The server's clock is 6 h 2 min behind your phone's"), because a clock that far off breaks package updates ("Release file is not valid yet"), sign-in codes and certificates.

- **Fix the clock** (administrators on a full phone, as on the web) sets the server's clock to your phone's time after the usual confirmation and fingerprint or PIN. It also turns network time on where a time service is installed, and saves the time to the hardware clock, so it stays right after a restart. A message says how far it moved, and whether network time is on.
- Operators and viewers see the warning with a **Date & time** button, and that an administrator can fix it.
- **Not now** hides the card until you open the app again.
- The gap is measured from the middle of the request, and only when the answer came back within 10 seconds, so a slow network never raises it.

The web panel offers the same since 7.9.70, from the browser's clock.

## Under the hood
- `lib/clock_skew.dart`: `clockSkew()`, `clockFarOff()`, the words, and `ClockSkewCard`.
- `lib/clock.dart`: `ClockSet`; `lib/api.dart`: `setClockFromPhone()` (`POST /clock/set`, contract section 34).
- `lib/models.dart`: `Summary.serverTime` (the summary's `time`), capability `clockSet`.
- `test/clock_skew_test.dart`, with a real answer from the panel (`test/fixtures/clock_set_774.json`).
