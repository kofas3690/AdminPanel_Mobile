import 'dart:convert';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/profiles.dart';
import 'package:adminpanel_mobile/servers.dart';
import 'package:adminpanel_mobile/store.dart';

class MemoryKv implements KeyValue {
  final Map<String, String> m;
  bool broken = false;
  MemoryKv([Map<String, String>? init]) : m = {...?init};
  void _check() { if (broken) throw StateError('keystore failure'); }
  @override
  Future<Map<String, String>> readAll() async { _check(); return {...m}; }
  @override
  Future<String?> read(String key) async { _check(); return m[key]; }
  @override
  Future<void> write(String key, String value) async { _check(); m[key] = value; }
  @override
  Future<void> delete(String key) async { _check(); m.remove(key); }
}

String fp(String c) => List.filled(64, c).join();
Pairing pr(String host, {String f = 'A', String token = 'tok', String user = 'kofi'}) => Pairing(host, fp(f), token, user, 'admin', 'ph_1', false);

const legacy = {'host': '10.0.0.5:8443', 'fp': 'ABCD', 'token': 'old-token', 'user': 'kofi', 'role': 'admin', 'phone_id': 'ph_9', 'ro': '1', 'evt_seen': '42', 'theme': 'dark'};

Future<ServerManager> mgrWith(MemoryKv kv) async {
  final m = ServerManager(PairingStore(kv: kv));
  await m.load();
  return m;
}

void main() {
  group('migration from the single pairing of 0.2 to 0.7', () {
    test('becomes one profile, keeps its secrets, alert position and theme, and removes the old keys', () async {
      final kv = MemoryKv(legacy);
      final all = await PairingStore(kv: kv).loadAll();
      expect(all.length, 1);
      final p = all.single;
      expect(p.id, legacyId);
      expect(p.pairing.host, '10.0.0.5:8443');
      expect(p.pairing.token, 'old-token');
      expect(p.pairing.readOnly, isTrue);
      expect(p.revoked, isFalse);
      expect(kv.m['evt_seen.$legacyId'], '42');
      expect(kv.m['srv_active'], legacyId);
      expect(kv.m['schema'], '2');
      expect(kv.m['theme'], 'dark');
      for (final k in legacyKeys) { expect(kv.m.containsKey(k), isFalse, reason: k); }
    });
    test('running it twice does not make a second server', () async {
      final kv = MemoryKv(legacy);
      final st = PairingStore(kv: kv);
      await st.loadAll();
      kv.m.remove('schema'); // as if it had been interrupted before the last step
      expect((await st.loadAll()).length, 1);
    });
    test('an interrupted migration that left the old keys behind is finished, not duplicated', () async {
      final kv = MemoryKv(legacy);
      final st = PairingStore(kv: kv);
      await st.loadAll();
      kv.m.addAll({'host': legacy['host']!, 'fp': legacy['fp']!, 'token': legacy['token']!});
      kv.m.remove('schema');
      expect((await st.loadAll()).length, 1);
    });
    test('storage from a newer app is refused, not rewritten', () async {
      final kv = MemoryKv({'schema': '3', 'host': 'h', 'fp': 'F', 'token': 't'});
      await expectLater(PairingStore(kv: kv).loadAll(), throwsA(isA<NewerStorage>()));
      expect(kv.m['schema'], '3');
      expect(kv.m['token'], 't');
      final m = ServerManager(PairingStore(kv: kv));
      await m.load();
      expect(m.loadError, contains('newer version'));
    });
    test('nothing paired before means an empty list', () async {
      expect(await PairingStore(kv: MemoryKv()).loadAll(), isEmpty);
    });
  });

  group('profile records', () {
    test('round trip', () {
      final p = ServerProfile(id: 's1', name: 'Lab', color: 2, icon: 3, pairing: pr('a:1'), status: 'warning', checkedAt: 99, alerts: true);
      final q = ServerProfile.tryParse(jsonDecode(jsonEncode(p.toJson())))!;
      expect(q.name, 'Lab');
      expect(q.color, 2);
      expect(q.icon, 3);
      expect(q.status, 'warning');
      expect(q.alerts, isTrue);
      expect(q.pairing.token, 'tok');
      expect(q.pairing.fingerprint, fp('A'));
    });
    test('tolerates unknown keys, bad numbers and unknown status', () {
      final q = ServerProfile.tryParse({'id': 's1', 'host': 'h', 'fingerprint': 'F', 'color': -4, 'icon': 'x', 'status': 'weird', 'extra': 1})!;
      expect(q.name, 'h');
      expect(q.color, 0);
      expect(q.icon, 0);
      expect(q.status, 'unknown');
      expect(q.revoked, isTrue); // no token
    });
    test('drops records without an id, host or fingerprint', () {
      expect(ServerProfile.tryParse({'host': 'h', 'fingerprint': 'F'}), isNull);
      expect(ServerProfile.tryParse({'id': 'a', 'fingerprint': 'F'}), isNull);
      expect(ServerProfile.tryParse({'id': 'a', 'host': 'h'}), isNull);
      expect(ServerProfile.tryParse('x'), isNull);
    });
    test('storage with garbage in it still gives the good servers, in order', () {
      final a = ServerProfile(id: 'a', name: 'A', pairing: pr('a:1'));
      final b = ServerProfile(id: 'b', name: 'B', pairing: pr('b:1'));
      final out = readProfiles({
        'srv.a': jsonEncode(a.toJson()), 'srv.b': jsonEncode(b.toJson()), 'srv.bad': '{not json', 'srv.x': '[]',
        'srv_order': jsonEncode(['b', 'ghost', 5]),
      });
      expect(out.map((e) => e.id), ['b', 'a']);
      expect(readProfiles({'srv_order': 'nope'}), isEmpty);
    });
    test('the next colour is one no server uses', () {
      ServerProfile s(int c) => ServerProfile(id: '$c', name: 'n', color: c, pairing: pr('h$c'));
      expect(nextColor([]), 0);
      expect(nextColor([s(0), s(1)]), 2);
      expect(nextColor([s(1)]), 0);
    });
    test('status words', () {
      expect(statusLabel('ok'), 'Healthy');
      expect(statusLabel('revoked'), 'Revoked');
      expect(statusLabel('nonsense'), 'Not checked');
    });
  });

  group('several servers', () {
    test('three can be paired, switched, renamed and unpaired one by one', () async {
      final kv = MemoryKv();
      final m = await mgrWith(kv);
      final a = await m.addPaired(pr('a.example:8443', f: 'A'));
      final b = await m.addPaired(pr('b.example:8443', f: 'B'));
      final c = await m.addPaired(pr('c.example:8443', f: 'C'));
      expect(m.servers.length, 3);
      expect(m.active!.id, c.id); // the newest is on screen
      expect({a.color, b.color, c.color}.length, 3); // different colours
      await m.select(a.id);
      expect(m.active!.id, a.id);
      await m.rename(b.id, '  Backup box  ');
      expect(m.byId(b.id)!.name, 'Backup box');
      await m.remove(b.id);
      expect(m.servers.map((s) => s.id), [a.id, c.id]);
      expect(kv.m.containsKey('srv.${b.id}'), isFalse);
      // a fresh start sees the same thing
      final m2 = await mgrWith(kv);
      expect(m2.servers.map((s) => s.pairing.host), ['a.example:8443', 'c.example:8443']);
      expect(m2.active!.id, a.id);
    });
    test('a 401 on one server clears only that server and hides nobody', () async {
      final m = await mgrWith(MemoryKv());
      final a = await m.addPaired(pr('a:1', f: 'A'));
      final b = await m.addPaired(pr('b:1', f: 'B'));
      await m.setAlerts(a.id, true);
      await m.revoke(a.id);
      final ra = m.byId(a.id)!;
      expect(ra.revoked, isTrue);
      expect(ra.status, 'revoked');
      expect(ra.alerts, isFalse);
      expect(ra.pairing.host, 'a:1'); // kept, so re-pairing is one scan
      expect(ra.pairing.fingerprint, fp('A'));
      expect(m.byId(b.id)!.revoked, isFalse);
      expect(m.servers.length, 2);
    });
    test('offline status of one server leaves the others alone', () async {
      final m = await mgrWith(MemoryKv());
      final a = await m.addPaired(pr('a:1', f: 'A'));
      final b = await m.addPaired(pr('b:1', f: 'B'));
      await m.setStatus(a.id, 'offline');
      await m.setStatus(b.id, 'ok', hostname: 'bravo');
      expect(m.byId(a.id)!.status, 'offline');
      expect(m.byId(b.id)!.status, 'ok');
      expect(m.byId(b.id)!.name, 'bravo'); // still called by its address, so it takes the hostname
      await m.rename(a.id, 'Mine');
      await m.setStatus(a.id, 'ok', hostname: 'alpha');
      expect(m.byId(a.id)!.name, 'Mine'); // a chosen name is never replaced
    });
    test('pairing the same panel again refreshes its token instead of adding a duplicate', () async {
      final m = await mgrWith(MemoryKv());
      final a = await m.addPaired(pr('a:1', f: 'A', token: 't1'));
      await m.rename(a.id, 'Mine');
      final again = await m.addPaired(pr('A:1', f: 'a', token: 't2')); // address case and fingerprint case differ
      expect(m.servers.length, 1);
      expect(again.id, a.id);
      expect(m.active!.name, 'Mine');
      expect(m.active!.pairing.token, 't2');
    });
    test('the fingerprint of a server cannot change by pairing it again from the add screen', () async {
      final m = await mgrWith(MemoryKv());
      await m.addPaired(pr('a:1', f: 'A'));
      expect(m.plan('a:1', fp('B')).error, contains('different certificate'));
      expect(await m.tryAdd(pr('a:1', f: 'B')), contains('different certificate'));
      expect(m.servers.single.pairing.fingerprint, fp('A'));
    });
    test('an explicit re-pair may change it, and keeps the name and look', () async {
      final m = await mgrWith(MemoryKv());
      final a = await m.addPaired(pr('a:1', f: 'A'));
      await m.rename(a.id, 'Mine');
      await m.revoke(a.id);
      expect(await m.tryAdd(pr('a:1', f: 'B', token: 'new'), replaceId: a.id), isNull);
      final r = m.byId(a.id)!;
      expect(r.pairing.fingerprint, fp('B'));
      expect(r.revoked, isFalse);
      expect(r.name, 'Mine');
      expect(r.color, a.color);
      expect(m.servers.length, 1);
    });
    test('re-pair may not move onto another server\'s address', () async {
      final m = await mgrWith(MemoryKv());
      final a = await m.addPaired(pr('a:1', f: 'A'));
      await m.addPaired(pr('b:1', f: 'B'));
      expect(m.plan('b:1', fp('B'), replaceId: a.id).error, contains('already uses'));
    });
    test('there is a limit', () async {
      final m = await mgrWith(MemoryKv());
      for (var i = 0; i < maxServers; i++) { await m.addPaired(pr('h$i:1', f: 'A')); }
      expect(m.plan('extra:1', fp('A')).error, contains('up to $maxServers'));
      expect(await m.tryAdd(pr('extra:1')), isNotNull);
      expect(m.servers.length, maxServers);
    });
    test('removing the one on screen moves to another; removing the last leaves none', () async {
      final m = await mgrWith(MemoryKv());
      final a = await m.addPaired(pr('a:1', f: 'A'));
      final b = await m.addPaired(pr('b:1', f: 'B'));
      await m.remove(b.id);
      expect(m.active!.id, a.id);
      await m.remove(a.id);
      expect(m.active, isNull);
      expect(m.servers, isEmpty);
    });
    test('alert position is kept per server and deleted with it', () async {
      final kv = MemoryKv();
      final m = await mgrWith(kv);
      final a = await m.addPaired(pr('a:1', f: 'A'));
      final b = await m.addPaired(pr('b:1', f: 'B'));
      await m.store.saveSeenEvent(a.id, 7);
      await m.store.saveSeenEvent(b.id, 9);
      expect(await m.store.loadSeenEvent(a.id), 7);
      expect(await m.store.loadSeenEvent(b.id), 9);
      await m.remove(a.id);
      expect(await m.store.loadSeenEvent(a.id), isNull);
      expect(await m.store.loadSeenEvent(b.id), 9);
    });
    test('the theme survives removing every server', () async {
      final kv = MemoryKv();
      final st = PairingStore(kv: kv);
      await st.saveTheme(ThemeMode.dark);
      final m = ServerManager(st);
      await m.load();
      final a = await m.addPaired(pr('a:1'));
      await m.remove(a.id);
      expect(kv.m['theme'], 'dark');
    });
  });

  group('storage failures never leave the app stuck', () {
    test('a failing keystore opens the pairing screen with an explanation', () async {
      final kv = MemoryKv()..broken = true;
      final m = ServerManager(PairingStore(kv: kv));
      await m.load();
      expect(m.loaded, isTrue);
      expect(m.servers, isEmpty);
      expect(m.loadError, isNotNull);
    });
    test('saving into a failing keystore is a message, not a crash', () async {
      final kv = MemoryKv();
      final m = await mgrWith(kv);
      kv.broken = true;
      expect(await m.tryAdd(pr('a:1')), contains('secure storage'));
    });
    test('the theme falls back to the phone setting', () async {
      final kv = MemoryKv()..broken = true;
      expect(await PairingStore(kv: kv).loadTheme(), ThemeMode.system);
      await PairingStore(kv: kv).saveTheme(ThemeMode.light); // must not throw
    });
  });

  group('notifications with several servers', () {
    AppEvent ev(int n) => AppEvent(id: 'evt_${n.toString().padLeft(6, '0')}', type: 'x', severity: 'critical', title: 'nginx failed');
    test('titles name the server and IDs differ per server', () {
      final a = composeNotes([ev(5)], serverId: 'sA', serverName: 'Lab');
      final b = composeNotes([ev(5)], serverId: 'sB', serverName: 'Web');
      expect(a.single.title, 'Lab: nginx failed');
      expect(a.single.id, isNot(b.single.id));
      expect(a.single.id, greaterThanOrEqualTo(0));
      expect(a.single.id, lessThanOrEqualTo(0x7FFFFFFF));
    });
    test('one server keeps the plain title', () {
      expect(composeNotes([ev(5)], serverId: 'sA').single.title, 'nginx failed');
    });
    test('a summary is named too', () {
      final n = composeNotes([ev(1), ev(2), ev(3), ev(4)], serverId: 'sA', serverName: 'Lab');
      expect(n.single.title, 'Lab: 4 new alerts');
    });
  });
}
