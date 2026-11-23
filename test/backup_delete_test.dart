import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/backups.dart';
import 'package:adminpanel_mobile/models.dart';

/// Answers produced by the panel's own 6.35.0 route code (test/fixtures/README.md).
Object? fx(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => (fx(name) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('the delete answer', () {
    test('a deleted copy, from a real panel', () {
      final r = DeleteResult.tryParse(body('delete_done_635'))!;
      expect(r.deleted, 'adminpanel-backup-20261120-020000.tar.gz');
      expect(r.remaining, 2);
    });
    test('refusals are not answers', () {
      for (final n in ['delete_only_635', 'delete_running_635', 'delete_gone_635']) {
        expect(DeleteResult.tryParse(body(n)), isNull, reason: n);
        expect((fx(n) as Map)['status'], anyOf(409, 404));
      }
    });
    test('anything that is not a clear answer is rejected, never guessed', () {
      expect(DeleteResult.tryParse(null), isNull);
      expect(DeleteResult.tryParse('text'), isNull);
      expect(DeleteResult.tryParse(env({'deleted': 'adminpanel-backup-20261120-020000.tar.gz'})), isNull);
      expect(DeleteResult.tryParse(env({'remaining': 2})), isNull);
      expect(DeleteResult.tryParse(env({'deleted': 'x', 'remaining': '2'})), isNull);
      expect(DeleteResult.tryParse({'ok': false, 'error': 'nope'}), isNull);
    });
  });

  group('capabilities', () {
    test('only a panel that says so, for this phone, allows deleting', () {
      final on = Capabilities.tryParse(body('capabilities_delete_635'))!;
      expect(on.backupDelete, isTrue);
      expect(on.feature('backup_delete'), isTrue);
      expect(on.restore, isFalse); // a separate switch from restoring
      final off = Capabilities.tryParse(env({'capabilities': {'backup_run': true}, 'features': {'backup_delete': true}}))!;
      expect(off.backupDelete, isFalse);
      final old = Capabilities.tryParse(env({'capabilities': {'backup_delete': true}, 'features': {'backups': true}}))!;
      expect(old.feature('backup_delete'), isFalse); // an older panel has no call, so the app shows no button
    });
  });
}
