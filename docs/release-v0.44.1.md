## Formatted release notes (0.44.1)
The release notes are drawn with their headings, lists, tables, bold, italic and code (`lib/md_lite.dart`, the same rules as the panel's `mdlite.js` from 6.60.1). It only draws text: no HTML, no images, nothing fetched; a link shows as underlined text. Works with panel 6.60.0 and later. Tests in `test/md_lite_test.dart`.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
