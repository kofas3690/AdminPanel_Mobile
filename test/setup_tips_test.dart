import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/setup.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/tips.dart';

/// Help for new users (app 0.72.0): the "Set up this server" list from real panel answers (7.9.66), and the tips' memory.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

class MemKv implements KeyValue {
  final Map<String, String> m = {};
  bool broken = false;
  @override
  Future<Map<String, String>> readAll() async => Map.of(m);
  @override
  Future<String?> read(String key) async { if (broken) throw Exception('no storage'); return m[key]; }
  @override
  Future<void> write(String key, String value) async { if (broken) throw Exception('no storage'); m[key] = value; }
  @override
  Future<void> delete(String key) async => m.remove(key);
}

void main() {
  test('the setup list from a real panel', () {
    final l = SetupList.tryParse(body('setup_7966'))!;
    expect(l.items.map((i) => i.id).toList(), ['alerts', 'backups', 'updates', 'firewall', 'hangguard', 'phone', 'uptime', 'vpn']);
    expect(l.done, 2);
    expect(l.total, 5);
    expect(l.allDone, isFalse);
    final by = {for (final i in l.items) i.id: i};
    expect(by['backups']!.done, isTrue);
    expect(by['alerts']!.done, isFalse);
    expect(by['alerts']!.screen, isNull);
    expect(SetupList.webWords(by['alerts']!), 'On the web panel: Alerts.');
    expect(by['hangguard']!.screen, 'hangguard');
    expect(by['phone']!.done, isTrue);
    expect(by['phone']!.optional, isTrue);
    expect(by['vpn']!.optional, isTrue);
  });

  test('an item that could not be checked is unknown, never done', () {
    final l = SetupList.tryParse(body('setup_unknown_7966'))!;
    expect(l.items[1].id, 'backups');
    expect(l.items[1].done, isNull);
    expect(l.done, 1);
  });

  test('odd values are left out, never invented', () {
    expect(SetupList.tryParse(env({'items': 'all'})), isNull);
    expect(SetupList.tryParse(env({'items': []})), isNull);
    final l = SetupList.tryParse(env({
      'items': [
        {'id': 'alerts', 'title': 'Get alerts', 'done': 'yes', 'screen': 'terminal', 'web': 'https://evil.example/'},
        {'id': '', 'title': 'x'},
        'x',
      ],
      'done': 99, 'total': 1,
    }))!;
    expect(l.items.length, 1);
    expect(l.items.first.done, isNull);
    expect(l.items.first.screen, isNull);
    expect(l.items.first.web, '');
    expect(l.done, 0);   // counted from the items, not the answer's own count
    expect(SetupList.webWords(l.items.first), 'On the web panel.');
  });

  test('tips: on, nothing seen at first; seen, off, reset are kept', () async {
    final kv = MemKv();
    final t = Tips.instance;
    await t.load(PairingStore(kv: kv));
    expect(t.on, isTrue);
    expect(t.welcomed, isFalse);
    expect(t.shows('home'), isTrue);
    expect(t.shows('nonsense'), isFalse);
    await t.markSeen('home');
    await t.markWelcomed();
    await t.setSetupHidden(true);
    await t.load(PairingStore(kv: kv));          // the app opens again
    expect(t.shows('home'), isFalse);
    expect(t.shows('performance'), isTrue);
    expect(t.welcomed, isTrue);
    expect(t.setupHidden, isTrue);
    await t.setOn(false);
    await t.load(PairingStore(kv: kv));
    expect(t.on, isFalse);
    expect(t.shows('performance'), isFalse);
    await t.reset();
    await t.load(PairingStore(kv: kv));
    expect(t.on, isTrue);
    expect(t.shows('home'), isTrue);
    expect(t.setupHidden, isFalse);
    expect(kv.m.keys.every((k) => k.startsWith('app_tips_')), isTrue);
  });

  test('tips: storage that cannot be read counts as new, and never throws', () async {
    final kv = MemKv()..broken = true;
    final t = Tips.instance;
    await t.load(PairingStore(kv: kv));
    expect(t.loaded, isTrue);
    expect(t.on, isTrue);
    await t.markSeen('uptime');                   // not saved, but holds for this run
    expect(t.shows('uptime'), isFalse);
  });

  test('every screen with tips has at least one, in plain words', () {
    for (final e in screenTips.entries) {
      expect(e.value, isNotEmpty, reason: e.key);
      for (final (title, text) in e.value) {
        expect(title.length, lessThan(40), reason: title);
        expect(text.length, lessThan(220), reason: text);
      }
    }
  });
}
