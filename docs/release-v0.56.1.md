## Built and released by GitHub
This version changes nothing in the app itself. From now on GitHub builds it on every push:
- **Android:** the release APKs, signed with the same release key as before, so they install over the app you have.
- **iPhone:** the unsigned `.ipa`, to install with Sideloadly or AltStore (see `docs/ios-from-windows.md`).
- **This release** was made that way: when the version is new, GitHub publishes it with these files.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
