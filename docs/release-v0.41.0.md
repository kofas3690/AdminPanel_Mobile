## Snippets (0.41.0, needs panel 6.54.0)
Under **More, Snippets** an administrator on a full phone sees their saved Terminal snippets from the web panel (6.53.0) and taps one to copy the command, for example into an SSH app. Look and copy only: the phone cannot add, change or delete them, and it has no Terminal, so nothing runs from it. Read-only phones and other roles do not see the item. Code: `lib/snippets.dart`, `lib/snippets_page.dart`; tests in `test/snippets_test.dart`.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
