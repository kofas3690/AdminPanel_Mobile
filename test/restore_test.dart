import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/restore.dart';

/// Answers produced by the panel's own 6.31.0 route code (test/fixtures/README.md).
Object? fx(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => (fx(name) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('capabilities', () {
    test('an administrator with the switch on may restore', () {
      final c = Capabilities.tryParse(body('capabilities_admin_631'))!;
      expect(c.restore, isTrue);
      expect(c.feature('restore'), isTrue);
    });
    test('an older panel, or the switch off, means no restore', () {
      final c = Capabilities.tryParse(body('capabilities_admin_612'))!;
      expect(c.restore, isFalse);
      expect(c.feature('restore'), isFalse);
      expect(Capabilities.tryParse(env({'capabilities': {'restore': false}, 'features': {'restore': true}}))!.restore, isFalse);
    });
  });

  group('the file list', () {
    test('the answer from a real panel', () {
      final f = RestoreFiles.tryParse(body('restore_files_631'))!;
      expect(f.name, 'adminpanel-backup-20261120-020000.tar.gz');
      expect(f.total, 3);
      expect(f.matched, 2);
      expect(f.truncated, isFalse);
      expect(f.files.map((e) => e.name), ['etc/hostname', 'etc']);
      expect(f.files[0].size, 9);
      expect(f.files[0].isDir, isFalse);
      expect(f.files[1].isDir, isTrue);
    });
    test('odd entries are skipped and odd kinds become "other"', () {
      final f = RestoreFiles.tryParse(env({'files': [
        {'name': 'a', 'size': 1, 'kind': 'f'}, {'name': '', 'size': 2}, 7, {'size': 3}, {'name': 'b', 'size': 'x', 'kind': 'zzz'},
      ]}))!;
      expect(f.files.map((e) => e.name), ['a', 'b']);
      expect(f.files[1].size, 0);
      expect(f.files[1].kind, 'o');
    });
    test('a huge list is bounded', () {
      final f = RestoreFiles.tryParse(env({'files': [for (var i = 0; i < 5000; i++) {'name': 'f$i', 'size': 1, 'kind': 'f'}]}))!;
      expect(f.files.length, 1000);
    });
    test('anything that is not a file list is rejected', () {
      expect(RestoreFiles.tryParse(null), isNull);
      expect(RestoreFiles.tryParse('x'), isNull);
      expect(RestoreFiles.tryParse(env({'nothing': 1})), isNull);
      expect(RestoreFiles.tryParse({'ok': false, 'error': {'message': 'no'}}), isNull);
    });
  });

  group('a restore', () {
    test('the answer from a real panel', () {
      final r = RestoreDone.tryParse(body('restore_done_631'))!;
      expect(r.folder, 'adminpanel-backup-20261120-020000');
      expect(r.restored, 2);
      expect(r.skipped, 0);
    });
    test('a refusal is not an answer', () {
      expect(RestoreDone.tryParse(body('restore_nothing_400')), isNull);
      expect(RestoreDone.tryParse(env({'restored': 1})), isNull);
    });
  });

  group('restored folders', () {
    test('the list from a real panel', () {
      final l = RestoredFolders.tryParse(body('restores_631'))!;
      expect(l.items.length, 1);
      expect(l.items[0].name, 'adminpanel-backup-20261120-020000');
      expect(l.items[0].files, 2);
      expect(l.items[0].size, 9);
    });
    test('junk is skipped and the list is bounded', () {
      final l = RestoredFolders.tryParse(env({'restores': [3, {'name': ''}, for (var i = 0; i < 30; i++) {'name': 'n$i', 'files': 1}]}))!;
      expect(l.items.length, 10);
      expect(RestoredFolders.tryParse(env({'restores': 'x'})), isNull);
    });
  });

  group('copy names', () {
    test('a copy or restored folder reads as a date and time', () {
      final a = copyLabel('adminpanel-backup-20261120-020000.tar.gz');
      expect(a, isNot(contains('adminpanel')));
      expect(a, contains('20 Nov'));
      expect(copyLabel('adminpanel-backup-20261120-020000'), a);
    });
    test('anything else is shown as it is', () {
      expect(copyLabel('something-else'), 'something-else');
      expect(copyLabel(''), '');
    });
  });
}
