# AdminPanel Mobile 0.76.26

## Files
With panel 7.9.129, **More** has **Files**, for administrators on a full phone. It has to be switched on first, in the web panel's File manager (Phone app, at the foot of the page).

- Connect as a Linux account with its password. You see and change only what that account may.
- **Remember it on this phone** keeps the password in the phone's encrypted storage. It is used only after your fingerprint or screen lock, always, whatever the Safety switch says, and it can't be remembered on a phone without a screen lock. Unpairing the server removes it.
- **Use sudo** for files that need root, for 30 minutes at most: with your fingerprint when the password is remembered, or by typing it.
- Look through folders, filter by name, and show hidden files. Press and hold an item, or tap its three dots, to rename it, see its versions or move it to the recycle bin (with Undo).
- Open a text file to read it, and tap **Edit** to change it (up to 100 KB; larger ones on the web). Each save keeps the old version. When a check of a system file stops a save, the app shows why. After a change to nginx, Apache or SSH settings it offers to reload the service.
- A file over 256 KB shows its end, which suits logs.
- **Earlier versions** show what changed since, and put one back.
- The **recycle bin** lists what was deleted and puts it back, never over something that is there now. Emptying it, moving files, permissions and owners stay on the web.
- With an older panel, or with the switch off, Files is not shown.
- New tests in test/files_test.dart, with the panel's own answers as fixtures.
