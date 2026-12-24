# AdminPanel Mobile 0.76.19

## Failed sign-in attempts
Needs panel 7.9.99. **More, Safety, Where I signed in from** now also lists **Failed attempts**: wrong passwords, and a right password with a wrong code. Each shows when, from which address and browser, how many tries, and whether they caused a lock-out.

- A right password with a wrong code means someone has the password. That row is in red, with a note at the top to change the password.
- Administrators on a full phone see another account's attempts when they pick that account.

## Under the hood
- `FailedSignin` and `KnownSignins.failed` in `lib/signin_known.dart` (contract section 54, feature `signin_failed`).
- `test/signin_failed_test.dart`, with a real answer from the panel (`signin_failed_799`).
