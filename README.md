# AdminPanel mobile (companion app, 0.1.0)

Monitor your AdminPanel server from your phone. This first version can pair, show the dashboard (CPU, memory, disk, alerts, backup, restart-needed) and unpair. Service buttons are wired in `api.dart` (`serviceAction`) but have no screen yet.

Needs **AdminPanel 6.3.0 or newer** on the server.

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

## Layout
- `lib/models.dart` QR payload parsing, summary model (tolerates missing parts)
- `lib/api.dart` pinned HTTPS client, pairing, summary, unpair, service action
- `lib/store.dart` secure token storage
- `lib/pair_page.dart` QR scan or typed details
- `lib/dashboard_page.dart` the dashboard, refreshes every 15 s, signs out by itself if the token is revoked
- `test/models_test.dart` parsing, pinning and summary tests

## Not yet tested
Nothing here has been compiled or run on a device yet (no Flutter in the build sandbox). Expect to fix small typing or package-version issues on the first `flutter run`; send me the messages and I will fix them.
