import 'package:flutter/services.dart' show PlatformException;
import 'package:local_auth/local_auth.dart';

enum AuthResult { ok, cancelled, unavailable, failed }

class AuthOutcome {
  final AuthResult result;
  final String? message; // plain words for the person, set for everything except ok
  const AuthOutcome(this.result, [this.message]);
  const AuthOutcome.ok() : this(AuthResult.ok);
  bool get ok => result == AuthResult.ok;
}

/// "Is the person holding the phone the one who owns it?" Fingerprint, face or the phone's PIN/pattern/password.
/// Behind an interface so tests (and a broken plugin) never reach the real thing.
abstract class DeviceAuth {
  Future<AuthOutcome> check(String reason);
}

class LocalDeviceAuth implements DeviceAuth {
  LocalDeviceAuth({LocalAuthentication? plugin}) : _la = plugin ?? LocalAuthentication();
  final LocalAuthentication _la;

  @override
  Future<AuthOutcome> check(String reason) async {
    try {
      if (!await _la.isDeviceSupported()) {
        return const AuthOutcome(AuthResult.unavailable, 'This phone has no screen lock. Set a PIN, pattern or fingerprint in Android settings first.');
      }
      final ok = await _la.authenticate(localizedReason: reason, options: const AuthenticationOptions(stickyAuth: true));
      return ok ? const AuthOutcome.ok() : const AuthOutcome(AuthResult.cancelled, 'Not confirmed. Nothing was sent.');
    } on PlatformException catch (e) {
      return fromPlatformCode(e.code, e.message);
    } catch (e) {
      return AuthOutcome(AuthResult.failed, 'The identity check could not run ($e).');
    }
  }
}

/// Turns the plugin's error codes into something a person can act on. Public so a test can cover every branch.
AuthOutcome fromPlatformCode(String code, String? message) {
  switch (code) {
    case 'no_fragment_activity':
      return const AuthOutcome(AuthResult.failed, 'This build of the app is missing a one-time Android step for the fingerprint check. Run tools/android_local_auth.ps1 (or .sh) and rebuild, or switch the check off in Safety settings.');
    case 'NotAvailable':
    case 'NotEnrolled':
    case 'PasscodeNotSet':
    case 'notAvailable':
    case 'notEnrolled':
    case 'passcodeNotSet':
      return const AuthOutcome(AuthResult.unavailable, 'This phone has no screen lock or fingerprint set up. Set one in Android settings first.');
    case 'LockedOut':
    case 'PermanentlyLockedOut':
    case 'lockedOut':
    case 'permanentlyLockedOut':
      return const AuthOutcome(AuthResult.failed, 'Too many wrong attempts. Unlock the phone with its PIN and try again later.');
    case 'auth_in_progress':
      return const AuthOutcome(AuthResult.failed, 'Another identity check is already open.');
    default:
      return AuthOutcome(AuthResult.failed, 'The identity check failed (${message == null || message.isEmpty ? code : message}).');
  }
}
