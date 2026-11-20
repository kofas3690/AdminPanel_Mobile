import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/health.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/profiles.dart';

Summary sum({int critical = 0, int warning = 0, double? disk, double? mem, double? cpu, bool reboot = false, String? backup, bool known = true}) => Summary(
      hostname: 'h', os: 'Ubuntu', role: 'admin', uptime: 100, cpu: cpu, mem: mem == null ? null : Usage(mem, 1, 2), disk: disk == null ? null : Usage(disk, 1, 2),
      critical: critical, warning: warning, alerts: const [], alertsKnown: known, rebootRequired: reboot, readOnly: false, backupLine: backup,
    );

ServerProfile prof(String id) => ServerProfile(id: id, name: id, pairing: Pairing('h:1', 'AA:BB', 'tok', 'u', 'admin', 'p', false));

void main() {
  group('healthScore', () {
    test('a quiet server is 100 and Good', () {
      final h = healthScore(sum(disk: 40, mem: 50, cpu: 10, backup: 'Last backup succeeded'));
      expect(h.score, 100);
      expect(h.word, 'Good');
      expect(h.reasons, isEmpty);
    });

    test('critical alerts weigh most and are explained', () {
      final h = healthScore(sum(critical: 1, warning: 2, disk: 96));
      expect(h.score, 100 - 25 - 16 - 20);
      expect(h.reasons.first, '1 critical alert'); // 25 points, more than the disk's 20
      expect(h.reasons, contains('Disk 96% full'));
      expect(h.level, 'critical'); // 39
    });

    test('every point taken off is listed and adds up', () {
      final h = healthScore(sum(critical: 1, warning: 2, disk: 96, backup: 'Last backup succeeded'));
      expect(h.points.length, h.reasons.length);
      expect(100 - h.points.fold<int>(0, (a, b) => a + b), h.score);
      expect(h.good, contains('Last backup succeeded'));
      expect(h.good, isNot(contains('No active alerts')));
      expect(healthScore(sum()).good, contains('No active alerts'));
    });

    test('never below 0 and the alert penalty is capped', () {
      final h = healthScore(sum(critical: 50, warning: 50, disk: 99, mem: 99, cpu: 99, reboot: true, backup: 'Last backup FAILED', known: false));
      expect(h.score, inInclusiveRange(0, 100));
      expect(h.word, 'Poor');
      expect(h.level, 'critical');
    });

    test('missing data never lowers the score by itself, an unreadable alert source does a little', () {
      expect(healthScore(sum()).score, 100);
      expect(healthScore(sum(known: false)).score, 95);
    });

    test('backup and restart', () {
      expect(healthScore(sum(backup: 'Last backup FAILED')).score, 85);
      expect(healthScore(sum(backup: 'No backup yet')).score, 95);
      expect(healthScore(sum(reboot: true)).score, 97);
    });

    test('real partial summary from the panel', () {
      final b = (jsonDecode(File('test/fixtures/summary_partial.json').readAsStringSync()) as Map)['body'];
      final s = Summary.fromJson(Map<String, dynamic>.from((b['data'] ?? b) as Map));
      final h = healthScore(s);
      expect(h.score, lessThan(100));
      expect(h.reasons, contains('2 warnings'));
    });
  });

  group('fleet', () {
    final good = FleetEntry(prof('a'), summary: sum(), health: healthScore(sum()));
    final bad = FleetEntry(prof('b'), summary: sum(critical: 2), health: healthScore(sum(critical: 2)));
    final down = FleetEntry(prof('c'), problem: 'offline');

    test('unreachable first, then lowest score; ties keep the order', () {
      final good2 = FleetEntry(prof('d'), summary: sum(), health: healthScore(sum()));
      expect(sortFleet([good, bad, down, good2]).map((e) => e.server.id), ['c', 'b', 'a', 'd']);
    });

    test('headline', () {
      expect(fleetHeadline([good, bad, down]), '1 of 3 servers are healthy, 1 unreachable');
      expect(fleetHeadline([good]), '1 of 1 server is healthy');
      expect(fleetHeadline([]), 'No servers paired');
    });
  });
}
