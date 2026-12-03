import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/cbackups.dart';
import 'package:adminpanel_mobile/models.dart';

/// Container and stack backups on the phone (panel 6.95.0, app 0.54.0): real answers from the panel's own code (*_695), and odd values.
Map<String, dynamic> fixture(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => fixture(name)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
String src(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');
const f1 = 'adminpanel-ctr--container--jellyfin--20261203-020000.tar.gz';
const f2 = 'adminpanel-ctr--container--jellyfin--20261204-020000.tar.gz';

void main() {
  test('one container: its backups newest first, and the schedule', () {
    final o = CBackupOverview.tryParse(body('cbackups_container_695'))!;
    expect(o.connected, isTrue);
    expect(o.backups.map((b) => b.file), [f2, f1]);
    expect(o.backups.first.size, 735051776);
    expect(o.schedule.enabled, isTrue);
    expect(o.schedule.chosen, isTrue);
    expect(o.schedule.keep, 7);
    expect(o.schedule.words, 'Mon, Tue, Wed, Thu, Fri at 02:30');
    expect(o.last.single.name, 'jellyfin');
    expect(o.failedWhy, '');
  });

  test('a stack whose scheduled backup failed says why', () {
    final o = CBackupOverview.tryParse(body('cbackups_stack_695'))!;
    expect(o.backups.single.kind, 'stack');
    expect(o.failedWhy, startsWith('The backup destination'));
    expect(CBackupOverview.tryParse(body('cbackups_all_695'))!.backups.length, 3);
  });

  test('back up now and put back, followed as jobs', () {
    expect(cbackupJobId(body('cbackups_run_695')), isNotNull);
    expect(cbackupJobId(body('cbackups_restore_695')), isNotNull);
    final d = CBackupJob.tryParse(body('cbackups_job_done_695'))!;
    expect(d.ok, isTrue);
    expect(d.file, f2);
    expect(d.size, 735051776);
    final f = CBackupJob.tryParse(body('cbackups_job_failed_695'))!;
    expect(f.ok, isFalse);
    expect(f.running, isFalse);
    expect(f.error, contains('not connected'));
    expect(fixture('cbackups_restore_wrong_695')['status'], 400);
  });

  test('administrators on a full phone only', () {
    final c = Capabilities.tryParse(body('capabilities_cbackups_695'))!;
    expect(c.containerBackups, isTrue);
    expect(c.feature('container_backups'), isTrue);
    expect(Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true}}))!.containerBackups, isFalse);
    expect(src('lib/dashboard_page.dart'), contains("(caps?.feature('container_backups') ?? false) && (caps?.containerBackups ?? false)"));
    final page = src('lib/cbackups_page.dart');
    expect(page, contains('needs: (c) => c.containerBackups'));
    expect(page, contains('typeToConfirm: true'));
    expect(page, contains('newIdempotencyKey()'));
  });

  test('odd values are left out, never invented', () {
    expect(CBackupOverview.tryParse(env({'connected': true})), isNull);
    final o = CBackupOverview.tryParse(env({'backups': [
      {'file': '../etc/passwd', 'kind': 'container', 'name': 'x', 'when': 1, 'size': 1},
      {'file': f1, 'kind': 'stack', 'name': 'jellyfin', 'when': 1, 'size': 1}, // kind does not agree with the file name
      {'file': f1, 'kind': 'container', 'name': 'jellyfin', 'when': 'soon', 'size': 1},
      {'file': f2, 'kind': 'container', 'name': 'jellyfin', 'when': 5, 'size': 10},
    ], 'schedule': {'enabled': 'yes', 'time': '2:30', 'days': [0, 9, 0, 'x'], 'keep': 500}, 'last': [{'t': 1, 'kind': 'box', 'name': 'a', 'ok': true}]}))!;
    expect(o.backups.single.file, f2);
    expect(o.schedule.enabled, isFalse);
    expect(o.schedule.time, '');
    expect(o.schedule.days, [0]);
    expect(o.schedule.keep, 10);
    expect(o.schedule.chosen, isNull);
    expect(o.last, isEmpty);
    expect(CBackupJob.tryParse(env({'id': 'xyz', 'status': 'done'})), isNull);
    expect(CBackupJob.tryParse(env({'id': 'abcdef0123456789', 'status': 'done', 'result': {'file': '../x', 'size': 3}}))!.file, '');
    expect(cbackupJobId(env({'job': '../../x'})), isNull);
    expect(const CBackupSchedule(days: [0, 1, 2, 3, 4, 5, 6], time: '03:00').words, 'Every day at 03:00');
  });
}
