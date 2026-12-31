import 'dart:convert';
import 'device_auth.dart';
import 'safety.dart';
import 'store.dart';

/// The Linux account this phone uses for a server's files, when the person chose to remember it (0.76.26). It is kept in the
/// phone's encrypted storage, and is only read after the phone's own fingerprint or screen lock check, whatever the Safety
/// switch says: without a screen lock it can't be remembered at all.
class FilesLogin {
  final PairingStore store;
  final Safety safety;
  final String serverId;
  const FilesLogin({required this.store, required this.safety, required this.serverId});

  /// The remembered account's name (no check needed to show it), or null.
  Future<String?> account() async => (await _read())?.$1;

  /// The password of [account], after the check. (password, null), or (null, why not).
  Future<(String?, String?)> password(String account, String reason) async {
    final v = await _read();
    if (v == null || v.$1 != account) return (null, 'Its password is not remembered on this phone.');
    final r = await safety.mustCheck(reason);
    if (!r.ok) return (null, r.result == AuthResult.cancelled ? 'Not confirmed.' : r.message ?? 'Not confirmed.');
    return (v.$2, null);
  }

  /// Remembers it, after the check. Returns why not, or null.
  Future<String?> remember(String account, String password) async {
    final r = await safety.mustCheck('Remember the password of $account');
    if (!r.ok) return r.message ?? 'Not confirmed, so the password is not remembered.';
    try {
      await store.saveFilesLogin(serverId, jsonEncode({'account': account, 'password': password}));
      return null;
    } catch (_) {
      return 'This phone could not keep the password.';
    }
  }

  Future<void> forget() async {
    try {
      await store.saveFilesLogin(serverId, null);
    } catch (_) {}
  }

  Future<(String, String)?> _read() async {
    try {
      final j = jsonDecode(await store.loadFilesLogin(serverId) ?? 'null');
      if (j is Map && j['account'] is String && j['password'] is String) return (j['account'] as String, j['password'] as String);
    } catch (_) {}
    return null;
  }
}
