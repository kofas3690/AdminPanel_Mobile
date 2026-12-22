# AdminPanel Mobile 0.75.8

## Free up space from the phone
Needs panel 7.9.81. Free space (Home, the disk card) shows three more things that can give space back: AdminPanel's own unpacked update kits, crash reports and old snap versions.

- **One-tap clean-up for the safe ones.** Administrators on a full phone get a **Clean up** button on the package cache, the unpacked update kits and the crash reports. It asks the usual confirmation, with fingerprint or PIN, then says how much was freed. These are only caches and reports the server makes again or never needs.
- **The rest stays on the web panel:** removing packages and old snap versions, and growing the volume.
- **New warnings** arrive like the other disk alerts: too little room on a big disk whatever its percentage, and "/ is filling up: full in about N".

## Under the hood
- `lib/freespace.dart`: `FreeSpaceIdea.cleanable` (only ever for `apt_cache`, `kits` and `crash`) and `FreeSpaceCleaned`; `lib/api.dart`: `cleanFreeSpace()` (contract section 21).
- `lib/freespace_page.dart`: the button and the confirmation. `lib/models.dart`: capability `freespaceClean`.
- `test/freespace_clean_test.dart`, with real answers from the panel (`freespace_781`, `freespace_clean_781`).
