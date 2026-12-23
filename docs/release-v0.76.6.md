# AdminPanel Mobile 0.76.6

## Where I signed in from
Needs panel 7.9.89. **More, Safety, Where I signed in from** lists the addresses and browsers this phone's account has signed in to the web panel from. Each one shows when it was last and first seen.

- **Forget** one you no longer use, such as a lost laptop or an old office. The next sign-in from it counts as new: you get a notice, and paired phones get **Not me**. Nothing is signed out.
- Every phone of the account can do this, also a look-only one, because it only makes the notices more watchful.

## Under the hood
- New `lib/signin_known.dart`: `KnownSignins` and `SigninKnownPage`. `lib/api.dart`: `knownSignins()` and `forgetKnownSignin()` (contract section 54). Feature `signin_known`.
- `test/signin_known_test.dart`, with real answers from the panel (`signin_known_789`, `signin_known_forgot_789`).
