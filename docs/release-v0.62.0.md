# AdminPanel Mobile 0.62.0

## Time servers (needs panel 7.9.36)
The Clock screen (More, Clock) has a new **Time servers** section, the same as Time servers on the web panel's Date & time page (7.9.35).

**For anyone who may view:** chrony's time servers, each with how it is doing: in use, usable, not reached, or seems wrong. The time servers the panel added are listed below them.

**For an administrator on a full phone:**
- **Add pool.ntp.org:** one press, when none of the time servers is reached. The button is filled in then, and plain otherwise.
- **Choose time servers:** up to 5 host names or addresses, separated by spaces or commas.
- **Back to the system's own:** removes only the time servers the panel added.

Each asks first, like every other change from the phone. The server waits up to about 20 seconds for a new time server to answer, and the screen says whether one did. If none answered, UDP port 123 out is blocked too.

**Why:** Ubuntu's chrony (25.10 and later) uses secure NTS time servers only, and NTS needs TCP port 4460 out. Where a network blocks it, the clock is never corrected, and sign-in codes for the web panel start to fail. Now this can be fixed from the phone.

With an older panel the screen is as before.

## Under the hood
- `lib/clock.dart`: `ClockHealth` reads `servers` and `chrony`; `ChronyServer`, `ClockServersSet`, `parseTimeServers`.
- `lib/api.dart`: `setClockServers` (`POST /api/mobile/v1/clock/servers`, Idempotency-Key).
- Capability `clockServers` (`clock_servers`), shown only with `features.clock_servers`.
- Test `test/clock_servers_test.dart` with 3 new fixtures recorded from the panel.
