# AdminPanel Mobile 0.72.0

## Help for new users
Like the web panel's page tours (panel 7.9.65), the app now shows people around.

- **Welcome:** three short slides the very first time the app opens, before the first server is paired: what the app is for, how to pair (on the web panel: Accounts, Panel access, Phones), and how it keeps actions safe. **Skip** or **Get started**.
- **Tips:** a short tip at the top of a screen the first time you open it: Overview, Performance, Uptime, Hang guard, Maintenance, Logs and More. **Next**, **Skip** or **Got it**, and **Turn off tips** on every tip.
- **Set up this server** (needs panel 7.9.66): on the home screen, the few things worth doing on a new server, each done, not done, or "?" (could not be checked).
  - Backups, automatic updates, Hang guard, Uptime and VPN open their screen in the app.
  - Alerts by email or chat, and the firewall, say where on the web panel.
  - It folds into one line when everything is done, and **Hide this list** removes it.
- **More, Tips and setup list:** turns tips and the list off or on, and **Show all tips again**.

Kept on this phone, with the app's other settings. With a panel older than 7.9.66 the list is not shown; tips work with any panel.

## Under the hood
- `lib/tips.dart`: `Tips` (the memory, never throws; storage that cannot be read counts as new), `ScreenTip`, `WelcomePage`, `TipsPage`, and `screenTips`.
- `lib/setup.dart`: `SetupList`, `SetupItem`, and `SetupCard`. Its counts are worked out from the items, and only the app's known screens are followed.
- `lib/api.dart`: `setup()`.
- `lib/store.dart`: `readSetting` and `writeSetting` (keys `app_...`).
- `lib/main.dart`: the welcome slides before the first pairing.
- `lib/dashboard_page.dart`: the card, `_openSetupScreen`, and the More item.
- The tip on each screen named above.
- Test `test/setup_tips_test.dart` with 2 fixtures recorded from the panel.
- `docs/server-contract-v1.md`: section 49.
