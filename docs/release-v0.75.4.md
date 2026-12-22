# AdminPanel Mobile 0.75.4

## Follow a panel that moved to another port
Needs panel 7.9.76. When an administrator moves the panel to another port (on the web: Panel access, The panel's port; or `sudo adminpanel-setup tls --port N`), the old port keeps answering for 14 days, and the panel tells a phone that uses it where it went.

- **The phone moves by itself.** It tries the same address with the new port, with the certificate it already trusts. When the panel answers there, the phone uses the new address from then on and says so. Your sign-in stays as it was, so no new code is needed.
- **When it cannot reach the new port** (a router or cloud firewall that lets only the old port through), Home says so, says until when the old port works, and how to fix it: open the new port there too, or type the address under Manage servers, Edit.
- **Fix:** after you changed a server's address under Edit (0.75.3), Home kept using the old address until the app was restarted. It now switches at once.

## Under the hood
- `lib/models.dart`: `Summary.movedPort` and `movedUntil` (the summary's `moved`, contract section 50); `PairPayload.withPort()`.
- `lib/dashboard_page.dart`: `_followMove()`, tried once each time Home opens, and the notice.
- `lib/main.dart`: Home's key includes the address, so a new address gives a new connection.
- `test/panel_moved_test.dart`.
