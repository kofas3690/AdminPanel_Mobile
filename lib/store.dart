import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'models.dart';

/// The token lives in the Android Keystore / iOS Keychain, never in plain preferences.
class PairingStore {
  static const _s = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  Future<Pairing?> load() async {
    final m = await _s.readAll();
    final host = m['host'], fp = m['fp'], token = m['token'];
    if (host == null || fp == null || token == null) return null;
    return Pairing(host, fp, token, m['user'] ?? '', m['role'] ?? '', m['phone_id'] ?? '', m['ro'] == '1');
  }

  Future<void> save(Pairing p) async {
    await _s.write(key: 'host', value: p.host);
    await _s.write(key: 'fp', value: p.fingerprint);
    await _s.write(key: 'token', value: p.token);
    await _s.write(key: 'user', value: p.user);
    await _s.write(key: 'role', value: p.role);
    await _s.write(key: 'phone_id', value: p.phoneId);
    await _s.write(key: 'ro', value: p.readOnly ? '1' : '0');
  }

  Future<void> clear() => _s.deleteAll();
}
