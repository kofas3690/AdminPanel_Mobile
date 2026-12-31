import 'package:flutter/foundation.dart';
import 'device_auth.dart';
import 'models.dart';
import 'store.dart';

/// True when [typed] is the server's name, ignoring case and surrounding spaces. An empty name never matches, so a
/// server whose name is unknown cannot be "confirmed" by typing nothing.
bool typedMatches(String typed, String expected) =>
    expected.trim().isNotEmpty && typed.trim().toLowerCase() == expected.trim().toLowerCase();

/// What the confirmation sheet needs to know about the server it is for. The sheet asks [fresh] for the panel's current
/// rights just before sending, so a screen that has been open for an hour cannot act on rights the person has lost.
class Guard {
  final Safety safety;
  final String serverName; // the nickname the person chose
  final String hostname; // what must be typed for the riskiest actions
  final Future<Capabilities?> Function() fresh; // null when the panel could not be asked
  const Guard({required this.safety, required this.serverName, required this.hostname, required this.fresh});
}

/// The phone-side safety switch: "ask for fingerprint or screen lock before changes". Off until the person turns it on,
/// and turning it on runs a real check first, so it can never be switched on in a way that locks them out of their own actions.
class Safety extends ChangeNotifier {
  Safety(this._store, {DeviceAuth? auth}) : _auth = auth ?? LocalDeviceAuth();
  final PairingStore _store;
  final DeviceAuth _auth;
  bool _on = true; // until the saved choice is read, the safe side
  bool loaded = false;

  bool get requireAuth => _on;

  /// Never throws. When the saved choice cannot be read the check stays ON (the safe side); the person can still switch it off.
  Future<void> load() async {
    final v = await _store.loadRequireAuth();
    _on = v ?? true;
    loaded = true;
    notifyListeners();
  }

  /// Ok to proceed? Without the switch, always yes; with it, only after the phone's own identity check.
  Future<AuthOutcome> authorise(String reason) async => _on ? _auth.check(reason) : const AuthOutcome.ok();

  /// The phone's own identity check whatever the switch says (0.76.26: before a remembered password is used).
  Future<AuthOutcome> mustCheck(String reason) => _auth.check(reason);

  /// Returns a message when the change was NOT made, otherwise null.
  /// On: the check must pass first. Off: the check must pass too, unless the phone cannot do a check at all
  /// (no screen lock, plugin missing), because then there is nothing left to protect and the person must not be stuck.
  Future<String?> setRequireAuth(bool on) async {
    if (on == _on) return null;
    final r = await _auth.check(on ? 'Turn on the fingerprint check' : 'Turn off the fingerprint check');
    if (on && !r.ok) return r.message ?? 'The check did not pass, so it was left off.';
    if (!on && r.result == AuthResult.cancelled) return 'Not confirmed, so the check stays on.';
    final saved = await _store.saveRequireAuth(on);
    if (!saved) return 'Could not save the choice on this phone.';
    _on = on;
    notifyListeners();
    return null;
  }
}
