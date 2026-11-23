## Delete a backup copy from the phone (0.31.0, needs panel 6.35.0)
Open a backup in the Backups history and tap **Delete this copy**. It is for removing a damaged copy or making room, and it is **off by default**: an administrator must switch on *Let administrators delete backup copies from the phone app* in the panel's Backups page (Phone). Only administrators on a full phone get the button.
- Asks for your fingerprint or PIN and for you to type the server's name, because a deleted copy is gone for good.
- The panel refuses to delete the last remaining copy, and while a backup or a check is running. The panel records who did it, with the phone's name.
- Needs panel 6.35.0; on an older panel there is no button.

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.
