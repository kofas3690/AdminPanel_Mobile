## iPhone icon fix (0.32.1, tooling only)
The iPhone build showed the Flutter logo because the icon settings file was named like a build flavour, so the icon tool wrote a side icon set instead of the real one. It is now `tools/icons_ios.yaml`. Delete `flutter_launcher_icons-ios.yaml` from your project if it is still there.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
