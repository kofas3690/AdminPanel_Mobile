import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'api.dart';
import 'distro.dart';
import 'health.dart';
import 'history.dart';
import 'models.dart';
import 'profiles.dart';
import 'store.dart';

class ServerError implements Exception {
  final String message;
  const ServerError(this.message);
  @override
  String toString() => message;
}

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// The list of paired servers, which one is on screen, and what the phone last learned about each.
/// Every change is saved at once, one record per server, so one server's trouble never touches another's.
class ServerManager extends ChangeNotifier {
  ServerManager(this.store, {HistoryCache? cache}) : cache = cache ?? HistoryCache();
  final PairingStore store;
  final HistoryCache cache; // saved performance history, one small file per server and range
  List<ServerProfile> servers = const [];
  String? activeId;
  bool loaded = false;
  String? loadError; // set when the saved servers could not be read
  final Set<String> checking = {}; // servers being probed right now
  // 0.74.0: what the server list shows beside each name, learned while checking it; kept in memory only, so a server
  // checked again shows fresh values and nothing about a server is written to the phone's storage
  final Map<String, int> scores = {}; // health score (the same rules as Home)
  final Map<String, String> systems = {}; // operating system, such as "Ubuntu 24.04.5 LTS"
  final Map<String, DistroInfo> logos = {}; // the system's logo, asked for once a session
  final Set<String> _logoTried = {};
  bool _disposed = false;

  ServerProfile? byId(String id) {
    for (final s in servers) { if (s.id == id) return s; }
    return null;
  }

  ServerProfile? get active => (activeId == null ? null : byId(activeId!)) ?? (servers.isEmpty ? null : servers.first);

  /// Reads the saved servers. Never throws and never waits more than 5 seconds: if the secure storage fails or is
  /// too slow the app opens on the pairing screen with [loadError] explaining why, instead of an endless spinner.
  Future<void> load() async {
    Object? last;
    for (var attempt = 0; attempt < 2; attempt++) { // the Keystore can be slow the first time after a start: one more try, with more time
      try {
        final wait = Duration(seconds: attempt == 0 ? 8 : 15);
        final all = await store.loadAll().timeout(wait);
        final act = await store.loadActive().timeout(wait);
        servers = all;
        activeId = act;
        loadError = null;
        last = null;
        break;
      } catch (e) {
        last = e;
        if (e is NewerStorage) break;
      }
    }
    if (last != null) {
      servers = const [];
      activeId = null;
      final e = last;
      loadError = e is NewerStorage
          ? e.toString()
          : 'The phone\'s secure storage did not answer, so saved servers could not be read (${e is TimeoutException ? 'timed out' : e is PlatformException ? '${e.code}: ${(e.message ?? '').split('\n').first}' : e.runtimeType}). Tap "Reset saved data" below, then pair again.';
    }
    if (activeId == null || byId(activeId!) == null) activeId = servers.isEmpty ? null : servers.first.id;
    loaded = true;
    _notify();
  }

  /// Clears the app's saved data when it cannot be read, then loads again. Never throws.
  Future<void> resetStorage() async {
    try {
      await store.wipeAll().timeout(const Duration(seconds: 15));
    } catch (_) {}
    await load();
  }

  void _notify() { if (!_disposed) notifyListeners(); }

  @override
  void dispose() { _disposed = true; super.dispose(); }

  /// Decides what pairing with [host] / [fingerprint] would do. [error] is why it must not happen; [targetId] is the
  /// existing server it would update (the same panel paired again, or the one being re-paired).
  ({String? error, String? targetId}) plan(String host, String fingerprint, {String? replaceId}) {
    ServerProfile? clash;
    for (final s in servers) {
      if (hostKey(s.pairing.host) == hostKey(host) && s.id != replaceId) clash = s;
    }
    final c = clash;
    if (replaceId != null) {
      if (byId(replaceId) == null) return (error: 'That server is no longer in the list.', targetId: null);
      if (c != null) return (error: 'Another server already uses that address.', targetId: null);
      return (error: null, targetId: replaceId);
    }
    if (c != null) {
      if (sameFingerprint(c.pairing.fingerprint) != sameFingerprint(fingerprint)) {
        return (error: 'A server at that address is already paired with a different certificate. Open Manage servers and use Re-pair on it.', targetId: null);
      }
      return (error: null, targetId: c.id); // the same panel again: refresh its token
    }
    if (servers.length >= maxServers) return (error: 'You can pair up to $maxServers servers. Unpair one first.', targetId: null);
    return (error: null, targetId: null);
  }

  /// Adds a freshly paired server, or replaces the pairing of [replaceId] (an explicit re-pair, the only way a
  /// fingerprint changes). The new or updated server becomes the one on screen.
  Future<ServerProfile> addPaired(Pairing p, {String? replaceId}) async {
    final pl = plan(p.host, p.fingerprint, replaceId: replaceId);
    if (pl.error != null) throw ServerError(pl.error!);
    final old = pl.targetId == null ? null : byId(pl.targetId!);
    final prof = old != null
        ? old.copyWith(pairing: p, status: 'unknown', checkedAt: 0, alerts: false)
        : ServerProfile(id: newServerId(), name: p.host, color: nextColor(servers), pairing: p);
    await store.saveProfile(prof);
    servers = old != null ? [for (final s in servers) s.id == prof.id ? prof : s] : [...servers, prof];
    activeId = prof.id;
    await store.saveActive(prof.id);
    _notify();
    return prof;
  }

  /// [addPaired] for screens: the reason instead of an exception.
  Future<String?> tryAdd(Pairing p, {String? replaceId}) async {
    try {
      await addPaired(p, replaceId: replaceId);
      return null;
    } on ServerError catch (e) {
      return e.message;
    } catch (_) {
      return 'The pairing worked but the phone could not save it (secure storage error). Try again.';
    }
  }

  Future<void> select(String id) async {
    if (byId(id) == null || id == activeId) return;
    activeId = id;
    await store.saveActive(id);
    _notify();
  }

  Future<void> _update(String id, ServerProfile Function(ServerProfile) f, {bool notify = true}) async {
    final i = servers.indexWhere((s) => s.id == id);
    if (i < 0) return;
    final n = f(servers[i]);
    servers = [...servers]..[i] = n;
    await store.saveProfile(n);
    if (notify) _notify();
  }

  Future<void> rename(String id, String name) async {
    var n = name.trim();
    if (n.isEmpty) return;
    if (n.length > 40) n = n.substring(0, 40);
    await _update(id, (s) => s.copyWith(name: n));
  }

  /// 0.75.3: the panel now answers at another address, usually because its port moved (adminpanel-setup tls --port N).
  /// The pinned certificate and the sign-in stay as they are; only where the phone reaches the panel changes, so no new
  /// pairing code is needed. Returns why it was not changed, or null.
  Future<String?> moveHost(String id, String host) async {
    final s = byId(id);
    if (s == null) return 'That server is no longer in the list.';
    final h = PairPayload.cleanHost(host);
    if (h == null) return 'Type the address as 192.168.1.5:9443 or panel.example.com:9443, with no path.';
    if (hostKey(h) == hostKey(s.pairing.host)) return null;
    final pl = plan(h, s.pairing.fingerprint, replaceId: id);
    if (pl.error != null) return pl.error;
    final p = s.pairing;
    final name = s.name == p.host ? h : s.name;   // a server still called by its address follows it
    await _update(id, (x) => x.copyWith(name: name, pairing: Pairing(h, p.fingerprint, p.token, p.user, p.role, p.phoneId, p.readOnly), status: 'unknown', checkedAt: 0));
    return null;
  }

  /// 0.75.6: the panel proved that its new certificate is its own (cert_proof.dart): trust that one from now on. Only
  /// ever called with a fingerprint that came with a valid proof.
  Future<void> repin(String id, String fingerprint) async {
    final s = byId(id);
    if (s == null) return;
    final p = s.pairing;
    await _update(id, (x) => x.copyWith(pairing: Pairing(p.host, PairPayload.normaliseFingerprint(fingerprint), p.token, p.user, p.role, p.phoneId, p.readOnly), status: 'unknown', checkedAt: 0));
  }

  Future<void> restyle(String id, {required int color, required int icon}) =>
      _update(id, (s) => s.copyWith(color: color % serverColors.length, icon: icon % serverIcons.length));

  Future<void> setAlerts(String id, bool on) async {
    final s = byId(id);
    if (s == null || s.alerts == on) return;
    await _update(id, (x) => x.copyWith(alerts: on));
  }

  /// Remembers how a server looked at its last check. A server that is still called by its address takes the
  /// hostname it reports as its name (a name the person chose is never touched).
  Future<void> setStatus(String id, String status, {String hostname = ''}) async {
    final s = byId(id);
    if (s == null || s.revoked) return;
    var name = s.name;
    if (hostname.isNotEmpty && name == s.pairing.host) name = hostname;
    final changed = s.status != status || name != s.name;
    final now = _now();
    if (!changed && now - s.checkedAt < 60) return;
    await _update(id, (x) => x.copyWith(status: status, checkedAt: now, name: name), notify: changed);
  }

  /// The panel answered 401: only this server's token is dropped. Its address and fingerprint stay, so one scan re-pairs it.
  Future<void> revoke(String id) async {
    final s = byId(id);
    if (s == null || s.revoked) return;
    final p = s.pairing;
    await _update(id, (x) => x.copyWith(pairing: Pairing(p.host, p.fingerprint, '', p.user, p.role, p.phoneId, p.readOnly), status: 'revoked', alerts: false));
  }

  /// Forgets one server and everything stored for it. The others stay.
  Future<void> remove(String id) async {
    if (byId(id) == null) return;
    await store.deleteProfile(id);
    await cache.deleteServer(id);
    servers = [for (final s in servers) if (s.id != id) s];
    if (activeId == id) {
      activeId = servers.isEmpty ? null : servers.first.id;
      if (activeId != null) await store.saveActive(activeId!);
    }
    _notify();
  }

  /// Asks every paired server for its health, all at once. A failing server shows as offline (or revoked on a 401)
  /// and never stops the others. Servers checked less than 20 seconds ago are skipped unless [force].
  Future<void> refreshAll({bool force = false}) async {
    final now = _now();
    final jobs = <Future<void>>[];
    for (final s in List.of(servers)) {
      if (s.revoked || checking.contains(s.id)) continue;
      if (!force && now - s.checkedAt < 20 && s.status != 'unknown') continue;
      jobs.add(_probe(s));
    }
    await Future.wait(jobs);
  }

  Future<void> _probe(ServerProfile s) async {
    checking.add(s.id);
    _notify();
    final c = PanelClient(s.pairing.host, s.pairing.fingerprint, token: s.pairing.token);
    try {
      final d = await c.summary();
      scores[s.id] = healthScore(d).score;
      if (d.os.isNotEmpty) systems[s.id] = d.os;
      await setStatus(s.id, statusFor(d), hostname: d.hostname);
      if (_logoTried.add(s.id)) {
        try {
          final l = await c.distro();          // panels before 6.63.0 have none: the list shows the server's own icon
          if (l != null && l.hasLogo) logos[s.id] = l;
        } catch (_) {}
      }
    } on ApiError catch (e) {
      if (e.unauthorised) {
        await revoke(s.id);
      } else {
        await setStatus(s.id, 'offline');
      }
    } catch (_) {
      await setStatus(s.id, 'offline');
    } finally {
      c.close();
      checking.remove(s.id);
      _notify();
    }
  }
}
