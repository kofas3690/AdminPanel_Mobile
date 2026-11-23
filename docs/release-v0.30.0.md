## iPhone from Windows (0.30.0, no panel change)
The app now runs on an iPhone. You need no Mac and no Apple Developer account: `.github/workflows/ios-unsigned.yml` builds an unsigned `.ipa` on GitHub's Mac (Actions tab, *iOS unsigned build*, *Run workflow*), and you install it from Windows with Sideloadly or AltStore using a free Apple ID. `tools/ios_setup.sh` (run by the workflow) creates the `ios` folder and adds the camera, Face ID and local-network texts and the iOS 15.5 minimum the scanner needs. Full steps in `docs/ios-from-windows.md`.
- Limits with a free Apple ID: the app must be refreshed every 7 days, no push alerts and no checks while the app is closed, no home-screen widget. Alerts show while the app is open.
- An iPhone has no USB tunnel: pair over the same Wi-Fi or over Tailscale/WireGuard, and allow *Local Network* when iOS asks.
- Android is unchanged.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
