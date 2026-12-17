import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/uptime.dart';

/// Uptime monitors on the phone (panel 7.9.42, app 0.65.0): real answers from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('the list: a website up, a port down, one paused', () {
    final l = UptimeList.tryParse(body('uptime_list_7942'))!;
    expect(l.monitors.map((m) => m.name), ['Nextcloud', 'Old blog', 'Postgres']);
    expect(l.count, {'up': 1, 'down': 1, 'pending': 0, 'paused': 1, 'waiting': 0});
    expect(l.keepDays, 30);
    expect(l.ordered.first.name, 'Postgres', reason: 'down first');
    final w = l.monitors.first;
    expect(w.kindWord, 'Website');
    expect(w.status, 'up');
    expect(w.statusWord, 'Up');
    expect(w.tone, 'ok');
    expect(w.up24, 100.0);
    expect(w.uptimeTone, 'ok');
    expect(w.beats.length, 55);
    expect(w.beats.every((b) => b.ok && b.ms != null), isTrue);
    expect(w.hasTimes, isTrue);
    final p = l.monitors.last;
    expect(p.statusWord, 'Down');
    expect(p.tone, 'bad');
    expect(p.msg, 'Connection refused');
    expect(p.beats.last.ok, isFalse);
    expect(p.beats.last.ms, isNull);
    expect(l.monitors[1].statusWord, 'Paused');
    expect(l.monitors[1].beats, isEmpty);
  });

  test('one monitor, its history, check now and pause', () {
    expect(Monitor.tryParse(envelopeData(body('uptime_one_7942')))!.name, 'Nextcloud');
    final h = UptimeHistory.tryParse(body('uptime_history_7942'))!;
    expect(h.range, '24h');
    expect(h.step, 360);
    expect(h.checks, 55);
    expect(h.failedBuckets, 0);
    expect(h.maxMs, isNotNull);
    expect(h.segments.length, 1);
    final c = Monitor.tryParse(envelopeData(body('uptime_check_7942')))!;
    expect(c.status, 'up');
    expect(c.msg, startsWith('Port '));
    final ps = Monitor.tryParse(envelopeData(body('uptime_pause_7942')))!;
    expect(ps.status, 'paused');
    expect(ps.paused, isTrue);
  });

  test('a gap breaks the line; a bucket with no time too', () {
    final h = UptimeHistory.tryParse(env({'range': '1h', 'step': 60, 'points': [
      {'t': 0, 'n': 1, 'ok': 1, 'ms': 10}, {'t': 60, 'n': 1, 'ok': 1, 'ms': 12}, {'t': 600, 'n': 1, 'ok': 1, 'ms': 11},
      {'t': 660, 'n': 1, 'ok': 0, 'ms': null}, {'t': 720, 'n': 1, 'ok': 1, 'ms': 9}]}))!;
    expect(h.segments.map((s) => s.length), [2, 1, 1]);
    expect(h.failedBuckets, 1);
    expect(h.maxMs, 12);
  });

  test('odd values are left out', () {
    final l = UptimeList.tryParse(env({'monitors': [
      {'id': 'not-an-id', 'name': 'x'},
      {'id': 'a' * 12, 'name': 'y', 'kind': 'gopher', 'status': 'exploded', 'up24': 140, 'beats': [[1, true, 5], ['x', true], [2, 'yes'], [3, false]], 'cert_left': 3},
      7,
    ], 'count': 'many'}))!;
    final m = l.monitors.single;
    expect(m.kind, '');
    expect(m.kindWord, 'Monitor');
    expect(m.status, 'waiting');
    expect(m.statusWord, 'Not checked yet');
    expect(m.up24, isNull);
    expect(m.uptimeTone, 'muted');
    expect(m.beats.map((b) => b.t), [1, 3]);
    expect(m.certWords, '', reason: 'only for a website');
    expect(l.count['up'], 0);
    expect(UptimeList.tryParse(env({'monitors': 'none'})), isNull);
    expect(UptimeHistory.tryParse(env({'step': 0, 'points': []})), isNull);
    expect(UptimeHistory.tryParse(env({'step': 60, 'points': [{'t': 1, 'n': 1, 'ok': 2}], 'range': 'forever'}))!.points, isEmpty);
  });

  test('words', () {
    expect(pctWords(99.999), '100 %');
    expect(pctWords(98.6789), '98.68 %');
    expect(pctWords(null), '–');
    expect(msWords(131.2), '131 ms');
    expect(msWords(2450), '2.45 s');
    final m = Monitor.tryParse({'id': 'b' * 12, 'kind': 'http', 'status': 'pending', 'cert_left': -2, 'up24': 96.0})!;
    expect(m.statusWord, 'Failing');
    expect(m.tone, 'warn');
    expect(m.certWords, 'expired');
    expect(m.uptimeTone, 'warn');
    expect(Monitor.tryParse({'id': 'b' * 12, 'kind': 'http', 'cert_left': 1})!.certWords, '1 day left');
    expect(isUptimeEvent('uptime_down') && isUptimeEvent('uptime_certificate') && !isUptimeEvent('alert'), isTrue);
  });

  test('who may manage', () {
    expect(Capabilities.tryParse(env({'role': 'admin', 'read_only': false, 'capabilities': {'view': true, 'uptime_manage': true}, 'features': {'uptime': true}}))!.uptimeManage, isTrue);
    expect(Capabilities.tryParse(env({'role': 'operator', 'read_only': false, 'capabilities': {'view': true}, 'features': {'uptime': true}}))!.uptimeManage, isFalse);
  });
}
