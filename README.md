# AdminPanel mobile (companion app, 0.7.1)

Monitor your AdminPanel server from your phone. It can pair, show the dashboard (CPU, memory, disk, alerts, backup, restart-needed), unpair, and has a **Services** screen: search, Failed filter, recent log lines, and Start / Stop / Restart with a confirmation (extra warning for nginx, ssh, the panel itself and network services). Look-only phones and viewers see the same screen without the buttons. An **Updates and restart** screen shows pending updates (security ones marked), checks for and installs updates with live progress, says whether a restart is needed, and books or cancels a restart (in 30 minutes, 1 hour, at 03:00, or a picked time).

An **Alerts** screen (the bell on the dashboard, with an unread count) lists what went wrong on the server, newest first, with filters, read marks and links to the right screen. Optionally the phone also checks for new alerts while the app is closed and shows a notification.

Needs **AdminPanel 6.3.0 or newer** on the server (**6.5.0** for alerts). With **6.4.0 or newer** the app asks the panel what this phone may do (the *Mobile API v1* contract, `docs/server-contract-v1.md`) and shows buttons only for what is allowed; on 6.3.x it falls back to the old role-based behaviour. Features from later roadmap phases (alerts, history, backups, audit) appear only when the panel says it has them.

## Look
Light and dark themes. The app follows the phone by default; the **three-dot menu** on the dashboard has *Theme: Match phone / Light / Dark*, and the choice is remembered (it survives unpairing). All colours live in `lib/ui.dart` (`AppColors.light`, `AppColors.dark` and `buildTheme()`); widgets read them with `context.c.ink`, `context.c.brand` and so on, so a theme change repaints everything. To retune the look, change those two palettes.

## Alerts and notifications (0.7.0)
- **Alert center:** needs panel 6.5.0. The panel keeps the log; read marks and filters are per phone.
- **While the app is closed:** *Alerts, Notification settings, Alerts while the app is closed*. Android runs a check about every 15 minutes (it chooses the exact time to save battery, so allow up to 15 to 30 minutes of delay), asks the panel what is new for this phone and shows a notification with the title only. It needs notification permission (Android asks) and the pinned connection to the panel to be reachable from the phone at that moment (for an SSH tunnel plus `adb reverse` setup, that means only while the tunnel is up, so for real use pair over Wi-Fi or a VPN). Unpairing stops the checks.
- **Updating from 0.6.0:** this version uses newer plugins, so the project needs Flutter 3.38.1 or newer (`flutter upgrade`; `flutter pub get` will say if it is too old). Then, once, run `.\tools\android_notifications.ps1` (Windows) or `sh tools/android_notifications.sh` (Linux/macOS). It enables Android *core library desugaring* in `android/app/build.gradle(.kts)`, which the notification plugin requires. `setup.ps1` and `setup.sh` do this for you on a fresh project.
- Push delivery (instant) is not built yet; the panel already records a provider for each phone, so it can be added without changing the screens.

## Server contract (Mobile API v1)
`docs/server-contract-v1.md` is the panel's contract with this app: versions, the reply and error envelope, request IDs, idempotency, paging, capabilities, the shared event model, and which action needs which right. The app never invents endpoints: each roadmap phase is built against the real panel, and `test/fixtures/` holds answers captured from a real panel 6.4.0 (not hand-written mock-ups). `tools/contract_check.py` checks a live panel against the same contract.

## How it stays safe
- **Pairing:** the panel shows a one-time QR code (Accounts, Panel access, Phones). It holds the panel address, the certificate fingerprint and a code that works once.
- **Certificate pinning:** the app does not trust any certificate authority. It connects only to a certificate whose SHA-256 equals the fingerprint from the QR, so a fake panel on the same Wi-Fi is refused. If you replace the panel's certificate, pair again.
- **No password on the phone:** only a long random token, kept in the Android Keystore / iOS Keychain. Revoke it any time from the panel, or with *Unpair this phone* in the app.
- The server decides what a phone may do. A phone can never open the terminal or file manager or change people and settings.

## First run (Windows)
One-time: install Flutter (flutter.dev, Windows) and Android Studio (for the Android SDK), then run `flutter doctor` until Android shows a tick. Turn on **Developer Mode** in Windows Settings (the plugins need it), and on the phone enable Developer options, then USB debugging.

In PowerShell, inside the extracted `adminpanel_mobile` folder:
```powershell
Set-ExecutionPolicy -Scope Process Bypass   # lets setup.ps1 run in this window only
.\setup.ps1            # generates android\, adds camera + internet permissions
flutter test          # the logic tests
flutter run           # phone plugged in
```
Windows can build the **Android** app only (an iPhone build needs a Mac). `setup.sh` is for Linux and macOS.
Using the Android emulator? It reaches your PC as `10.0.2.2`, so the panel must be reachable there; a real phone on the same Wi-Fi or VPN is simpler.

The phone must reach the panel's address (same Wi-Fi, VPN, or a tunnel), and that address must pass the panel's sign-in address list if you turned it on.

## Checking the server side without a phone
`tools/contract_check.py` plays the phone with real pinned TLS against a running panel and checks every field the app reads (Linux or macOS, Python 3 with pyotp; see its header for the environment variables).

## Name and icon
`setup` already sets the app name to AdminPanel and builds the launcher icon from `assets/icon` (`dart run flutter_launcher_icons`). For a project set up earlier, run `.\tools\polish.ps1`.

## Layout
- `lib/models.dart` QR payload parsing, summary model (tolerates missing parts)
- `lib/api.dart` pinned HTTPS client, pairing, summary, unpair, service action
- `lib/store.dart` secure token storage
- `lib/pair_page.dart` QR scan or typed details
- `lib/services_page.dart` the services list and the per-service sheet (logs and buttons)
- `lib/updates_page.dart` updates, install progress and the scheduled restart
- `lib/ui.dart` the light and dark themes and the shared widgets (panel, pill, ring gauge, tiles)
- `lib/dashboard_page.dart` the dashboard, refreshes every 15 s, signs out by itself if the token is revoked
- `test/models_test.dart` parsing, pinning, summary, services and updates tests
- `test/ui_test.dart` builds the shared widgets in both themes

## Not yet tested
Nothing here has been compiled or run on a device yet (no Flutter in the build sandbox). Expect to fix small typing or package-version issues on the first `flutter run`; send me the messages and I will fix them.
