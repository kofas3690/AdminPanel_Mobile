import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/backups.dart';

/// Answers produced by the panel's own 6.7.0 route code over a scripted backup helper (see test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('overview from the panel', () {
    test('idle with nothing recorded yet', () {
      final o = BackupOverview.tryParse(body('backups_idle'))!;
      expect(o.state, 'idle');
      expect(o.busy, isFalse);
      expect(o.canRun, isTrue);
      expect(o.last, isNull);
      expect(o.lastSuccess, isNull);
      expect(o.copiesCount, 0);
      expect(o.config.destinationLabel, 'This server (local folder)');
      expect(o.config.destinationReady, isTrue);
      expect(o.config.sources, ['/etc', '/home']);
      expect(o.health.level, 'warning');
      expect(o.diskFree, 5000);
    });

    test('after a failure: last failed, last good kept, retention warning', () {
      final o = BackupOverview.tryParse(body('backups_failed'))!;
      expect(o.last!.ok, isFalse);
      expect(o.last!.error, 'disk full');
      expect(o.last!.outcome, 'Failed');
      expect(o.lastSuccess!.ok, isTrue);
      expect(o.lastSuccess!.name, startsWith('adminpanel-backup-'));
      expect(o.copiesCount, 3);
      expect(o.copiesBytes, 6000);
      expect(o.keep, 3);
      expect(o.removesOldest, isTrue);
      expect(o.health.level, 'critical');
    });

    test('a running backup cannot be started again and shows progress', () {
      final o = BackupOverview.tryParse(body('backups_running'))!;
      expect(o.state, 'running');
      expect(o.running, isTrue);
      expect(o.busy, isTrue);
      expect(o.canRun, isFalse);
      expect(o.blockedReason, 'A backup is already running.');
      expect(o.partialBytes, 777);
      expect(o.elapsedSeconds, greaterThanOrEqualTo(0));
      expect(o.runningSince, isNotNull);
    });

    test('can_run is ignored unless the state is idle', () {
      final j = env({'state': 'starting', 'can_run': true});
      expect(BackupOverview.tryParse(j)!.canRun, isFalse);
      expect(BackupOverview.tryParse(env({'state': 'something-new', 'can_run': true}))!.canRun, isFalse);
      expect(BackupOverview.tryParse(env({'state': 'something-new'}))!.busy, isTrue);
    });

    test('tolerates missing, null and odd fields', () {
      final o = BackupOverview.tryParse(env({'state': 'idle', 'config': 'x', 'copies': null, 'health': [], 'last': 5, 'running': 'no'}))!;
      expect(o.canRun, isFalse); // the panel did not say it is safe
      expect(o.config.schedule, 'off');
      expect(o.health.title, 'Backup status unknown');
      expect(o.last, isNull);
      expect(o.copiesCount, 0);
    });

    test('anything that is not a backup answer is rejected', () {
      expect(BackupOverview.tryParse(null), isNull);
      expect(BackupOverview.tryParse('x'), isNull);
      expect(BackupOverview.tryParse({'ok': false, 'error': {}}), isNull);
      expect(BackupOverview.tryParse(env({'nope': 1})), isNull);
      expect(BackupOverview.tryParse(body('error_401')), isNull);
    });
  });

  group('history', () {
    test('real answer, newest first', () {
      final h = BackupHistory.tryParse(body('backups_history'))!;
      expect(h.items.length, 2);
      expect(h.count, 3);
      expect(h.items.first.t, greaterThanOrEqualTo(h.items.last.t));
      expect(h.items.first.available, isTrue);
    });

    test('skips rows it cannot read and bounds a huge list', () {
      final rows = [for (var i = 0; i < 300; i++) {'t': i, 'ok': true}, 'junk', {'ok': true}];
      final h = BackupHistory.tryParse(env({'items': rows, 'count': 302}))!;
      expect(h.items.length, maxBackupRows);
      expect(BackupHistory.tryParse(env({'items': 'x'})), isNull);
    });

    test('a cancelled run is not a failure', () {
      final r = BackupRun.tryParse({'t': 5, 'ok': false, 'cancelled': true})!;
      expect(r.outcome, 'Cancelled');
    });
  });

  group('helpers', () {
    test('idempotency keys have the shape the panel accepts and differ', () {
      final re = RegExp(r'^[A-Za-z0-9._-]{8,64}$');
      final a = newIdempotencyKey(), b = newIdempotencyKey();
      expect(re.hasMatch(a), isTrue);
      expect(a, isNot(b));
      expect(newIdempotencyKey(Random(1)), newIdempotencyKey(Random(1))); // injectable for tests
    });

    test('durations and schedules read naturally', () {
      expect(fmtDuration(null), 'unknown');
      expect(fmtDuration(42), '42 s');
      expect(fmtDuration(125), '2 min 5 s');
      expect(fmtDuration(3 * 3600 + 20 * 60), '3 h 20 min');
      expect(scheduleText('daily', 2), 'Every day at 02:00');
      expect(scheduleText('weekly', 13), 'Every week at 13:00');
      expect(scheduleText('off', null), 'Off');
      expect(scheduleText('', null), 'Unknown');
    });

    test('the real conflict answer carries a readable message', () {
      final e = body('backups_cancel_none') as Map;
      expect((e['error'] as Map)['message'], 'No backup is running.');
    });
  });
}
