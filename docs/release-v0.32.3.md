## iPhone: push wording and widget switch (0.32.3)
The Push alerts page now says to install ntfy from the App Store on an iPhone (Google Play or F-Droid on Android). On an iPhone install with no App Group (free Apple ID) the widget switch is greyed out, because the widget cannot get numbers there. The app itself cannot alert you while closed on an iPhone without a paid Apple account; ntfy can.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
