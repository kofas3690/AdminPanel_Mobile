# AdminPanel Mobile 0.76.18

## End a session from the recent sign-ins
Needs panel 7.9.97. In **More, Safety, Where I signed in from**, each recent sign-in that is still signed in has **End it**. After a question, that browser is signed out of the web panel at once.

- Any phone of the account can end its own sessions, also a look-only one, as with Not me.
- Administrators on a full phone can do it for the account they picked.

## Under the hood
- `RecentSignin.id`; `endSignin()` in `lib/api.dart` (contract section 54, feature `signin_end_session`).
- `test/signin_end_test.dart`, with a real answer from the panel (`signin_end_797`).
