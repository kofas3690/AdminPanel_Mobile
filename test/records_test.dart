import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/records.dart';

/// Answers produced by the panel's own 6.9.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('audit page', () {
    test('real first page', () {
      final p = AuditPage.tryParse(body('audit_page'))!;
      expect(p.items, isNotEmpty);
      expect(p.matching, 16);
      expect(p.nextCursor, isNotNull);
      expect(p.actors, contains('boss'));
      expect(p.actions!.any((a) => a.name == 'login_failed'), isTrue);
      expect(p.items.first.ip, '203.0.113.7');
      expect(p.items.first.ipMasked, '203.0.113.x');
    });

    test('filtered page has no further cursor', () {
      final p = AuditPage.tryParse(body('audit_filtered'))!;
      expect(p.nextCursor, isNull);
      expect(p.items.length, p.matching);
    });

    test('junk and unknown values are tolerated', () {
      final p = AuditPage.tryParse(env({
        'items': [
          {'id': 'a-1', 't': 1700000000, 'actor': 'x', 'action': 'brand_new', 'result': 'strange', 'detail': {'k': 1, 'o': {}}},
          {'id': 5}, 'junk', null,
          {'id': 'a-2', 't': 'soon'},
        ],
      }))!;
      expect(p.items.length, 1);
      expect(p.items.first.result, 'info');
      expect(p.items.first.label, 'brand_new');
      expect(p.items.first.detail, {'k': '1'});
      expect(p.actors, isNull);
    });

    test('not an answer at all', () {
      expect(AuditPage.tryParse('<html>'), isNull);
      expect(AuditPage.tryParse(env({'items': 'x'})), isNull);
      expect(AuditPage.tryParse({'ok': false}), isNull);
    });
  });

  group('timeline and incidents', () {
    test('real timeline', () {
      final t = Timeline.tryParse(body('timeline'))!;
      expect(t.items.length, 10);
      expect(t.gaps, isEmpty);
      expect(t.items.first.isAction, isTrue);
      expect(t.items.first.actor, 'kofi');
      for (var i = 1; i < t.items.length; i++) {
        expect(t.items[i].t, greaterThanOrEqualTo(t.items[i - 1].t)); // oldest first
      }
    });

    test('a source that failed is reported as a gap', () {
      final t = Timeline.tryParse(env({
        'items': [],
        'window': {'from': 1, 'to': 2},
        'sources': {'actions': {'ok': false, 'note': 'The audit log could not be read.'}, 'alerts': {'ok': true}},
      }))!;
      expect(t.gaps, ['The audit log could not be read.']);
    });

    test('real incidents', () {
      final l = Incident.parseList(body('incidents'))!;
      expect(l.length, 1);
      expect(l.first.ongoing, isTrue);
      expect(l.first.targets, contains('nginx.service'));
      expect(l.first.end, greaterThanOrEqualTo(l.first.start));
    });

    test('incident list is bounded and junk is skipped', () {
      final many = [for (var i = 0; i < 100; i++) {'id': 'i$i', 'title': 't', 'start': i, 'end': i + 1}];
      final l = Incident.parseList(env({'items': [...many, 'x', {'id': 1}]}))!;
      expect(l.length, maxIncidents);
    });
  });

  group('exports', () {
    test('csvCell guards formulas and quotes', () {
      expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
      expect(csvCell('+1'), "'+1");
      expect(csvCell('-2'), "'-2");
      expect(csvCell('@x'), "'@x");
      expect(csvCell('a,b'), '"a,b"');
      expect(csvCell('say "hi"'), '"say ""hi"""');
      expect(csvCell('two\nlines'), 'two lines');
      expect(csvCell(''), '');
    });

    test('isoUtc', () {
      expect(isoUtc(0), '1970-01-01 00:00:00Z');
    });

    test('audit CSV masks addresses by default choice and never leaks the full one', () {
      final rows = AuditPage.tryParse(body('audit_page'))!.items;
      final masked = auditCsv(rows, maskAddresses: true);
      expect(masked.contains('203.0.113.7'), isFalse);
      expect(masked.contains('203.0.113.x'), isTrue);
      final full = auditCsv(rows, maskAddresses: false);
      expect(full.contains('203.0.113.7'), isTrue);
      expect(masked.split('\r\n').length, rows.length + 2); // header + rows + trailing empty
    });

    test('audit text and timeline exports', () {
      final rows = AuditPage.tryParse(body('audit_page'))!.items;
      expect(auditText(rows, maskAddresses: true, serverName: 'Lab', filters: 'Range: 24 h'), contains('Audit log - Lab'));
      final t = Timeline.tryParse(body('timeline'))!;
      final text = timelineText(t, serverName: 'Lab', heading: 'Timeline');
      expect(text, contains('Backup started'));
      expect(timelineCsv(t).split('\r\n').length, t.items.length + 2);
    });

    test('timeline text states gaps', () {
      final t = Timeline.tryParse(env({
        'items': [], 'window': {'from': 1, 'to': 2},
        'sources': {'actions': {'ok': false, 'note': 'Audit unreadable.'}, 'alerts': {'ok': true}},
      }))!;
      expect(timelineText(t, serverName: 'Lab', heading: 'Timeline'), contains('Audit unreadable.'));
    });
  });
}
