# AdminPanel Mobile 0.70.0

## Hang guard on the phone (needs panel 7.9.57)
The web's Hang guard page (panel 7.9.48) comes to the phone: **More, Hang guard**.

- **Last boot:** whether the boot before this one ended by shutting down normally. If it stopped without shutting down, you see when, what the log shows (out of memory, a processor stuck, a task blocked, a kernel error, disk errors), and the newest lines from the log. **Logs of its last minutes** opens Logs at the ten minutes before it stopped.
- **Protections:** **Free memory before the server freezes** (earlyoom), **Restart by itself after a kernel crash**, and **Keep the log across restarts**, each with a switch for an administrator on a full phone. **Turn on everything recommended** turns on what is off. Every change asks for confirmation, and for your fingerprint or PIN when that is switched on.
- **Also:** memory, swap and the hardware watchdog.

The panel's alert after a boot that stopped now opens this screen when you tap it.

Anyone who may view can read it. With an older panel the item is not shown.

## Under the hood
- `lib/hangguard.dart`: `HangGuard`, `LastBoot`, `HangSign`, `Protection` (a tolerant parser: unknown ids and kinds are left out).
- `lib/hangguard_page.dart`: the screen.
- `lib/api.dart`: `hangGuard`, `hangGuardSet` (one protection, or all recommended with `item` null; Idempotency-Key).
- `lib/models.dart`: capability `hangguard_manage`.
- `lib/dashboard_page.dart`: the More item (with `features.hangguard`) and the alert's `screen` `hangguard`.
- `lib/notifications_page.dart`: the icon for `server_stopped`.
- Test `test/hangguard_test.dart` with 4 fixtures recorded from the panel.
- `docs/server-contract-v1.md`: section 47.
