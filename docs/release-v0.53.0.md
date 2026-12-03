## Restart and shut down (needs panel 6.93.0)
**More, Restart or shut down** restarts or shuts down the server.
- **Directly**, on an administrator's full (not read-only) phone, when an administrator has switched it on in the web panel (**Updates, Scheduled reboot, Phone**; off by default). You type the server's own name first, and the fingerprint or PIN check runs when it is switched on in Safety.
- **Otherwise**, the screen offers **Ask to restart** and **Ask to shut down**: a different administrator approves in **Approvals**. Shut down is now on the Approvals list too.
- **Shut down warns** that the server does not come back by itself: it needs the provider's console or its power button.
- **Refused while a software update runs.** A retry after a lost connection never restarts twice.

Code: `lib/power.dart` (`PowerState`, `PowerStarted`, `powerWord`, `powerImpacts`), `lib/power_page.dart`, API calls in `lib/api.dart`, `Capabilities.powerNow`, `lib/approvals.dart` and `lib/approvals_page.dart` (`poweroff`), `lib/dashboard_page.dart`. Tests: `test/power_test.dart`, with 9 answers recorded from the panel's own code (`*_693`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
