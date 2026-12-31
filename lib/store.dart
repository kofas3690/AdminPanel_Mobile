import 'dart:convert';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'profiles.dart';

/// The few storage calls the app needs, so tests can use memory instead of the Android Keystore.
abstract class KeyValue {
  Future<Map<String, String>> readAll();
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _SecureKv implements KeyValue {
  const _SecureKv();
  // Two ways to keep secrets on Android. The first (EncryptedSharedPreferences) fails on some phones with a PlatformException
  // from the Keystore; then the app uses the second (the plugin's own AES key in the Keystore), for this run and every later one,
  // because the first never answers on that phone. resetOnError drops data that can no longer be decrypted (pair again).
  static const _a = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: true));
  static const _b = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: true));
  static bool _useB = false;

  static Future<T> _go<T>(Future<T> Function(FlutterSecureStorage s) f) async {
    if (!_useB) {
      try {
        return await f(_a);
      } on PlatformException {
        _useB = true;
      }
    }
    return f(_b);
  }

  /// Last resort: removes everything saved by either way.
  static Future<void> wipe() async {
    for (final s in const [_a, _b]) {
      try { await s.deleteAll(); } catch (_) {}
    }
    _useB = false;
  }

  @override
  Future<Map<String, String>> readAll() => _go((s) => s.readAll());
  @override
  Future<String?> read(String key) => _go((s) => s.read(key: key));
  @override
  Future<void> write(String key, String value) => _go((s) => s.write(key: key, value: value));
  @override
  Future<void> delete(String key) => _go((s) => s.delete(key: key));
}

/// The saved data was written by a newer app than this one; reading or "migrating" it could damage it.
class NewerStorage implements Exception {
  const NewerStorage();
  @override
  String toString() => 'These saved servers were made by a newer version of the app. Update the app.';
}

/// Server profiles (tokens included) live in the Android Keystore / iOS Keychain, never in plain preferences.
///
/// Layout (schema 2): `srv.<id>` one JSON record per server, `srv_order` the list of IDs, `srv_active` the one on screen,
/// `evt_seen.<id>` the newest alert that server showed this phone, `theme`, and `schema` = "2".
/// One record per server means the background check and the app never overwrite each other's servers.
class PairingStore {
  PairingStore({KeyValue? kv}) : _s = kv ?? const _SecureKv();
  final KeyValue _s;

  /// Last resort when the secure storage cannot be read: removes everything the app saved there (servers must be paired again).
  Future<void> wipeAll() async {
    if (_s is _SecureKv) {
      await _SecureKv.wipe();
    } else {
      for (final k in (await _s.readAll()).keys) { await _s.delete(k); }
    }
  }

  Future<List<ServerProfile>> loadAll() async {
    var m = await _s.readAll();
    final v = int.tryParse(m['schema'] ?? '');
    if (v != null && v > 2) throw const NewerStorage();
    if (m['schema'] != '2') {
      await _migrate(m);
      m = await _s.readAll();
    }
    return readProfiles(m);
  }

  /// One-time move from the single flat pairing of 0.2 to 0.7. The old keys are deleted last, and `schema` after them,
  /// so if this is interrupted it simply runs again and writes the same record.
  Future<void> _migrate(Map<String, String> m) async {
    final p = legacyProfile(m);
    if (p != null) {
      await saveProfile(p);
      // Delete the old keys only once the new record reads back correctly; otherwise stop and keep them.
      final back = readProfiles(await _s.readAll()).where((x) => x.id == p.id);
      if (back.isEmpty || back.first.pairing.token != p.pairing.token) throw StateError('migration could not be verified');
      await _s.write('srv_active', p.id);
      final seen = m['evt_seen'];
      if (seen != null) await _s.write('evt_seen.${p.id}', seen);
    }
    for (final k in legacyKeys) {
      if (m.containsKey(k)) await _s.delete(k);
    }
    await _s.write('schema', '2');
  }

  Future<void> saveProfile(ServerProfile p) async {
    await _s.write('srv.${p.id}', jsonEncode(p.toJson()));
    final o = await _order();
    if (!o.contains(p.id)) {
      o.add(p.id);
      await _s.write('srv_order', jsonEncode(o));
    }
  }

  /// Removes one server and everything stored for it. Other servers and the theme are untouched.
  Future<void> deleteProfile(String id) async {
    await _s.delete('srv.$id');
    await _s.delete('evt_seen.$id');
    await _s.delete('instant_ep.$id');
    await _s.delete('files_login.$id');
    final o = await _order();
    o.remove(id);
    await _s.write('srv_order', jsonEncode(o));
    if (await _s.read('srv_active') == id) await _s.delete('srv_active');
  }

  Future<List<String>> _order() async {
    try {
      final j = jsonDecode(await _s.read('srv_order') ?? '[]');
      if (j is List) return [for (final x in j) if (x is String) x];
    } catch (_) {}
    return [];
  }

  Future<String?> loadActive() => _s.read('srv_active');
  Future<void> saveActive(String id) => _s.write('srv_active', id);

  /// The newest alert of one server that the phone has already shown or seen (so the background check never repeats one).
  Future<int?> loadSeenEvent(String id) async => int.tryParse(await _s.read('evt_seen.$id') ?? '');
  Future<void> saveSeenEvent(String id, int seq) => _s.write('evt_seen.$id', '$seq');

  /// Instant alerts (0.38.0): the servers registered with UnifiedPush, and the push address each panel was last given.
  Future<List<String>> loadInstantIds() async {
    try {
      final j = jsonDecode(await _s.read('instant_ids') ?? '[]');
      if (j is List) return [for (final x in j) if (x is String) x];
    } catch (_) {}
    return [];
  }
  Future<void> saveInstantIds(List<String> ids) => _s.write('instant_ids', jsonEncode(ids));
  Future<String?> loadInstantEndpoint(String id) => _s.read('instant_ep.$id');
  Future<void> saveInstantEndpoint(String id, String? url) => url == null ? _s.delete('instant_ep.$id') : _s.write('instant_ep.$id', url);

  /// The "ask for fingerprint or screen lock" choice. false = never set (off); null = could not be read, which callers
  /// treat as ON. Never throws, never waits long.
  /// A plain setting of this app (0.72.0: the tips). Throws when the phone's storage cannot be read.
  Future<String?> readSetting(String key) => _s.read('app_$key').timeout(const Duration(seconds: 5));

  Future<void> writeSetting(String key, String value) => _s.write('app_$key', value).timeout(const Duration(seconds: 5));

  /// The Linux account and password for a server's files (0.76.26), only when the person chose to remember them. Read and
  /// written through files_login.dart, which asks for the phone's lock first.
  Future<String?> loadFilesLogin(String id) => _s.read('files_login.$id').timeout(const Duration(seconds: 5));
  Future<void> saveFilesLogin(String id, String? json) =>
      (json == null ? _s.delete('files_login.$id') : _s.write('files_login.$id', json)).timeout(const Duration(seconds: 5));

  Future<bool?> loadRequireAuth() async {
    try {
      final v = await _s.read('safety_auth').timeout(const Duration(seconds: 5));
      return v == '1';
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveRequireAuth(bool on) async {
    try {
      await _s.write('safety_auth', on ? '1' : '0').timeout(const Duration(seconds: 5));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Never throws and never waits long: a broken or slow keystore must not keep the app on its spinner.
  Future<ThemeMode> loadTheme() async {
    try {
      final v = await _s.read('theme').timeout(const Duration(seconds: 5));
      return v == 'light' ? ThemeMode.light : v == 'dark' ? ThemeMode.dark : ThemeMode.system;
    } catch (_) {
      return ThemeMode.system;
    }
  }

  Future<void> saveTheme(ThemeMode m) async {
    try { await _s.write('theme', m == ThemeMode.light ? 'light' : m == ThemeMode.dark ? 'dark' : 'system'); } catch (_) {}
  }
}
