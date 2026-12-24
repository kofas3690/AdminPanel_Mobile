# AdminPanel Mobile 0.76.20

## Someone has the password
With panel 7.9.101, when someone types the right password but a wrong two-step code, the phone gets a critical alert at once: **Someone has the password of <account>**, with the address and browser. The two-step code stopped them, but the password should be changed.

- Tapping the alert opens that account's sign-ins and failed attempts. On an administrator's phone, another account's alert opens that account's lists.
- The alert has its own icon in Activity.
- Only administrators and the account itself get it.
- With an older panel nothing changes. An older app shows the alert's text.
- New test: test/signin_guess_test.dart, with the panel's own answer as its fixture.
