# AdminPanel Mobile 0.75.5

## New sign-in alerts, with Not me
Needs panel 7.9.77. When someone signs in to the web panel from an address or a browser that the account has not used before, the phone gets a warning in Activity, and a notification when alerts are on.

- **Tap the alert** to see which account, from which address, with which browser (such as "Chrome on Linux"), and when.
- **Not me: sign it out** ends that session at once, after the usual confirmation and fingerprint or PIN. Other sessions of the account keep working. It then says to change the password and recovery codes on the web panel.
- **Who can:** your own account's phones (also a look-only one, since it only takes access away), and administrators on a full phone for any account. Others see the details and who can sign it out.
- **Privacy:** other people's sign-ins reach administrators' phones only. Everyone else sees only their own account's.

## Under the hood
- New `lib/signin.dart`: `SigninInfo`, `NotMeResult` and `SigninSheet`; `lib/api.dart`: `notMe()` (`POST /signins/not-me`, contract section 51).
- `lib/models.dart`: capability `signinEndAny`. `lib/dashboard_page.dart`: the `signin` screen. `lib/notifications_page.dart`: its icon.
- `test/signin_test.dart`.
