## Clocks in Fleet overview (0.48.0, needs panel 6.66.0)
Each server card in **Fleet overview** says when that server's clock is wrong. That is either its own verdict ("The clock is 5.1 hours behind the hardware clock..."), or more than 2 minutes from this phone's clock: "Its clock is 5 min behind this phone's". A line at the top counts such servers. Open the server, then **More, Clock** to fix it.

The comparison takes the middle of the request as the moment the server answered, and is not made when a request took over 10 seconds.

The extras of each card (its AdminPanel version, its schedule and its clock) are now asked at the same time, so a slow server costs 8 seconds at most, not 8 for each.

The panel's `fleet_clock` alert (6.67.0: a server on that panel's Servers page has a clock that is off) shows a clock icon and opens Fleet overview.

Code: `lib/fleet.dart`, `lib/health.dart` (`FleetEntry.clockLine`), `lib/fleet_page.dart`, `clockSkewFrom` in `lib/clock.dart`. Tests: `test/fleet_clock_test.dart`.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
