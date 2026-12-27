# AdminPanel Mobile 0.76.25

## Update all on the Installed tab
With panel 7.9.109, the App store's **Installed** tab has **Update all** when any app has an update. It is for administrators on a full phone.

- It first shows what each app will get: a newer build of its tag, a stack's newer image, or a newer fix version (for example 1.29.3 to 1.29.4). It also shows what is left out and why: a stopped app, an update held after a rollback, or a bigger new version, which you change on the app's own page.
- Then it asks (with your fingerprint when that is on), and updates them one at a time. Each one is watched, and put back as it was if it does not stay up. A failed app does not stop the others.
- Followed live: which app is being updated, then each result (updated, put back, or not updated, with why).
- It never runs at the same time as the panel's automatic update or the Containers screen's Update all.
- With an older panel the button is not shown.
- New tests in test/installed_test.dart, with the panel's own answers as fixtures.
