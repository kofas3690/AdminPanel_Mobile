import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/backups.dart';
import 'package:adminpanel_mobile/models.dart';

/// Answers produced by the panel's own 6.34.0 route code (test/fixtures/README.md).
Object? fx(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => (fx(name) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('the check answer', () {
    test('a good copy, from a real panel', () {
      final r = CheckResult.tryParse(body('check_ok_633'))!;
      expect(r.ok, isTrue);
      expect(r.name, 'adminpanel-backup-20261122-020000.tar.gz');
      expect(r.entries, 16796);
      expect(r.checkedT, isNotNull);
      expect(r.error, isNull);
    });
    test('a damaged copy is an answer with a reason', () {
      final r = CheckResult.tryParse(body('check_damaged_633'))!;
      expect(r.ok, isFalse);
      expect(r.entries, isNull);
      expect(r.error, contains('damaged'));
    });
    test('anything that is not a clear answer is rejected, never guessed', () {
      expect(CheckResult.tryParse(null), isNull);
      expect(CheckResult.tryParse('text'), isNull);
      expect(CheckResult.tryParse(env({'name': 'adminpanel-backup-20261122-020000.tar.gz'})), isNull);
      expect(CheckResult.tryParse(env({'name': 'adminpanel-backup-20261122-020000.tar.gz', 'ok': 'yes'})), isNull);
      expect(CheckResult.tryParse(env({'ok': true})), isNull);
      expect(CheckResult.tryParse({'ok': false, 'error': 'nope'}), isNull);
    });
  });

  group('what the checks found', () {
    test('every copy in the history says whether it was checked', () {
      final h = BackupHistory.tryParse(body('history_checked_633'))!;
      final by = {for (final r in h.items) r.name!: r};
      expect(by['adminpanel-backup-20261122-020000.tar.gz']!.checked, isNull);
      expect(by['adminpanel-backup-20261121-020000.tar.gz']!.checked!.ok, isTrue);
      expect(by['adminpanel-backup-20261121-020000.tar.gz']!.checked!.t, 1800000600);
      expect(by['adminpanel-backup-20261120-020000.tar.gz']!.checked!.ok, isFalse);
    });
    test('an older panel says nothing, which means "never checked"', () {
      expect(BackupRun.tryParse({'t': 5, 'ok': true, 'name': 'adminpanel-backup-20261120-020000.tar.gz'})!.checked, isNull);
    });
    test('an odd result is dropped, never invented', () {
      expect(CopyCheck.tryParse(null), isNull);
      expect(CopyCheck.tryParse({'t': 0, 'ok': true}), isNull);
      expect(CopyCheck.tryParse({'t': 5}), isNull);
      expect(CopyCheck.tryParse({'t': 5, 'ok': 'true'}), isNull);
      expect(CopyCheck.tryParse({'t': 5, 'ok': false})!.ok, isFalse);
      final r = BackupRun.tryParse({'t': 5, 'ok': true, 'checked': {'t': 'x', 'ok': true}})!;
      expect(r.checked, isNull);
    });
  });

  group('capabilities', () {
    test('the feature flag is what says the panel has the check call', () {
      final c = Capabilities.tryParse(env({'capabilities': {'backup_run': true}, 'features': {'backup_check': true}}))!;
      expect(c.backupRun, isTrue);
      expect(c.feature('backup_check'), isTrue);
      final old = Capabilities.tryParse(env({'capabilities': {'backup_run': true}, 'features': {'backups': true}}))!;
      expect(old.feature('backup_check'), isFalse);
    });
  });
}
