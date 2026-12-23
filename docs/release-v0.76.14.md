# AdminPanel Mobile 0.76.14

## Administrators manage others' known sign-ins
Needs panel 7.9.92. In **More, Safety, Where I signed in from**, an administrator on a full phone now gets an **Account** picker. Choose a person to see the addresses and browsers their account has signed in from, and **Forget** one for them, for example after they lost a laptop. The next sign-in from it gets a notice again.

- Others, and look-only phones, see only their own account's lists, as before.
- The panel records who forgot what, and for whom.

## Under the hood
- `KnownSignins.accounts`; `knownSignins(account:)` and `forgetKnownSignin(..., account:)` in `lib/api.dart` (contract section 54, capability `signin_known_any`).
- `test/signin_known_any_test.dart`, with a real answer from the panel (`signin_known_any_792`).
