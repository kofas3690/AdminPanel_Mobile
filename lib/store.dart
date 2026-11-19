import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'models.dart';

/// The token lives in the Android Keystore / iOS Keychain, never in plain preferences.
class PairingStore {
  static const _s = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<Pairing?> load() async {
    try {
      final m = await _s.readAll();
      final host = m['host'], fp = m['fp'], token = m['token'];
      if (host == null || fp == null || token == null) return null;
      return Pairing(
        host,
        fp,
        token,
        m['user'] ?? '',
        m['role'] ?? '',
        m['phone_id'] ?? '',
        m['ro'] == '1',
      );
    } catch (_) {
      return null;
    }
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

  /// Forgets the pairing but keeps the look (theme) the person chose.
  Future<void> clear() async {
    for (final k in const [
      'host',
      'fp',
      'token',
      'user',
      'role',
      'phone_id',
      'ro',
      'evt_seen',
    ]) {
      await _s.delete(key: k);
    }
  }

  /// The newest alert the phone has already shown or seen (so the background check never repeats one).
  Future<int?> loadSeenEvent() async =>
      int.tryParse(await _s.read(key: 'evt_seen') ?? '');
  Future<void> saveSeenEvent(int seq) =>
      _s.write(key: 'evt_seen', value: '$seq');

  Future<ThemeMode> loadTheme() async {
    try {
      final v = await _s.read(key: 'theme');
      return v == 'light'
          ? ThemeMode.light
          : v == 'dark'
          ? ThemeMode.dark
          : ThemeMode.system;
    } catch (_) {
      return ThemeMode.system;
    }
  }

  Future<void> saveTheme(ThemeMode m) => _s.write(
    key: 'theme',
    value: m == ThemeMode.light
        ? 'light'
        : m == ThemeMode.dark
        ? 'dark'
        : 'system',
  );
}
