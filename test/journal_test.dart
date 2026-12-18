import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/journal.dart';

/// Answers captured from panel 7.9.46 (tests/test_mobile_journal.py; see test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the newest entries, oldest first, with their cursors', () {
    final l = JournalList.tryParse(body('journal_list_7946'))!;
    expect(l.entries.length, 50);
    expect(l.more, isTrue);
    expect(l.lines, 50);
    expect(l.entries.last.m, 'line 179');
    expect(l.entries.last.c, l.cursor);
    expect(l.entries.first.t, lessThan(l.entries.last.t));
    expect(l.entries.where((e) => e.p == 3), isNotEmpty);
    expect({for (final e in l.entries) e.u}, {'nginx', 'sshd'});
  });

  test('the chart: bars of errors, warnings and the rest', () {
    final v = JournalVolume.tryParse(body('journal_volume_7946'))!;
    expect(v.step, 300);
    expect(v.to - v.from, 21600);
    expect(v.total, 180);
    expect(v.partial, isFalse);
    expect(v.errors, 18);
    expect(v.buckets.fold<int>(0, (a, b) => a + b.total), 180);
    expect(v.peak, greaterThan(0));
  });

  test('one entry: a chosen few fields', () {
    final d = JournalDetail.tryParse(body('journal_entry_7946'))!;
    expect(d.m, 'line 10');
    expect(d.p, 3);
    expect(d.fields['_PID'], '1010');
    expect(d.fields.containsKey('_CMDLINE'), isFalse);
    expect(fieldWords['_PID'], 'Process');
  });

  test('the sources', () {
    expect(parseSources(body('journal_sources_7946')), ['nginx', 'sshd']);
  });

  test('odd answers', () {
    expect(JournalList.tryParse({'ok': true, 'data': {'entries': 'x'}}), isNull);
    expect(JournalVolume.tryParse(null), isNull);
    expect(JournalDetail.tryParse({'ok': true, 'data': {'m': 'x'}}), isNull);
    expect(parseSources({'ok': true, 'data': {}}), isNull);
    final l = JournalList.tryParse({'ok': true, 'data': {'entries': [{'t': 1, 'p': 99, 'm': 'x'}, 'junk', {'m': 'no time'}], 'cursor': 'c'}})!;
    expect(l.entries.single.p, 6); // an unknown priority reads as info
    expect(l.more, isFalse);
    final v = JournalVolume.tryParse({'ok': true, 'data': {'buckets': [[0, 1, 2, 3], [60], 'x'], 'step_seconds': 0}})!;
    expect(v.buckets.single.total, 6);
    expect(v.step, 60);
  });

  test('levels and names', () {
    expect([for (var p = 0; p < 8; p++) prioLevel(p)], ['err', 'err', 'err', 'err', 'warn', 'other', 'other', 'other']);
    expect(prioName(3), 'Error');
    expect(prioName(42), 'Info');
    expect(journalRanges.last, 'boot');
    expect(journalRangeSeconds['boot'], isNull);
  });
}
