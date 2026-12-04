import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/offsite.dart';
import 'package:adminpanel_mobile/models.dart';

/// The copy to another server on the phone (panel 7.0.0, app 0.55.0): real answers from the panel's own code (*_700), and odd values.
Map<String, dynamic> fixture(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;
Object? body(String name) => fixture(name)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
String src(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  test('where the backups go, and the last copies newest first', () {
    final o = OffsiteOverview.tryParse(body('offsite_700'))!;
    expect(o.setUp, isTrue);
    expect(o.enabled, isTrue);
    expect(o.where, 'bk@backup.example.com:2222 in web1');
    expect(o.schedule, 'Every day at 04:00');
    expect(o.mirror, isTrue);
    expect(o.keyType, 'ED25519');
    expect(o.fingerprint, 'SHA256:z0X68ZdqObriFoLSYcS5+lKU2PItNmdvo0e4ZlsaMxY');
    expect(o.failing, isTrue);
    expect(o.last!.error, contains('refused the key'));
    expect(o.history.map((h) => h.ok), [false, true]);
    final good = o.history[1];
    expect(good.sentFiles, 2);
    expect(good.deleted, 1);
    expect(good.who, 'the daily copy');
    expect(good.words, '2 files sent (${formatBytes(1470103552)}), 1 removed there, in 1 min 35 s');
    expect(o.lastOk, good.t);
    expect(o.stale, isFalse);
    expect(o.running, isFalse);
  });

  test('old, and not set up yet', () {
    expect(OffsiteOverview.tryParse(body('offsite_stale_700'))!.stale, isTrue);
    final n = OffsiteOverview.tryParse(body('offsite_not_set_up_700'))!;
    expect(n.setUp, isFalse);
    expect(n.fingerprint, '');
    expect(n.last, isNull);
    expect(n.history, isEmpty);
    expect(n.where, '');
    expect(n.schedule, 'The daily copy is off');
    expect(fixture('offsite_run_not_set_up_700')['status'], 400);
    expect(fixture('offsite_run_busy_700')['status'], 409);
  });

  test('Copy now, followed as a job', () {
    expect(offsiteJobId(body('offsite_run_700')), isNotNull);
    final d = OffsiteJob.tryParse(body('offsite_job_done_700'))!;
    expect(d.ok, isTrue);
    expect(d.result!.ok, isTrue);
    expect(d.result!.sentFiles, 1);
    expect(d.result!.who, 'boss');
    expect(d.lines.last, startsWith('Done:'));
    final f = OffsiteJob.tryParse(body('offsite_job_failed_700'))!;
    expect(f.ok, isFalse);
    expect(f.running, isFalse);
    expect(f.error, contains('refused the key'));
    expect(f.result!.ok, isFalse);
  });

  test('administrators on a full phone only; the key never comes', () {
    final c = Capabilities.tryParse(body('capabilities_offsite_700'))!;
    expect(c.offsite, isTrue);
    expect(c.feature('offsite'), isTrue);
    expect(Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true}}))!.offsite, isFalse);
    final dash = src('lib/dashboard_page.dart');
    expect(dash, contains("(caps?.feature('offsite') ?? false) && (caps?.offsite ?? false)"));
    expect(dash, contains("e.type == 'backup_offsite_failed' && _canOffsite"));
    expect(src('lib/backups_page.dart'), contains('if (widget.canOffsite)'));
    final page = src('lib/offsite_page.dart');
    expect(page, contains('needs: (c) => c.offsite'));
    expect(page, contains('newIdempotencyKey()'));
    // the key's fields and the key itself; an error may still name the authorized_keys file in words
    final raw = jsonEncode(body('offsite_700'));
    expect(raw.contains('"public_key"') || raw.contains('"authorized_keys_line"') || raw.contains('ssh-ed25519') || raw.contains('AAAAC3'), isFalse);
    expect(raw, contains('authorized_keys there'));
  });

  test('odd values are left out, never invented', () {
    expect(OffsiteOverview.tryParse(env({'host': 'x'})), isNull);
    final o = OffsiteOverview.tryParse(env({'set_up': true, 'host': '2001:db8::5', 'port': 99999, 'hour': 30, 'user': 'bk', 'path': '',
        'trusted': {'key_type': 'ED25519', 'fingerprint': 'SHA256:short'}, 'last_ok': -5, 'last': {'t': 'now', 'ok': true},
        'history': [{'t': 5, 'ok': 'yes'}, {'t': 0, 'ok': true}, {'t': 7, 'ok': true, 'sent_files': -3, 'secs': 4}, 'x']}))!;
    expect(o.port, 22);
    expect(o.hour, 4);
    expect(o.where, 'bk@[2001:db8::5]');
    expect(o.fingerprint, '');
    expect(o.lastOk, 0);
    expect(o.last, isNull);
    expect(o.history.single.t, 7);
    expect(o.history.single.sentFiles, 0);
    expect(o.history.single.words, 'Nothing new to send, in 4 s');
    expect(OffsiteJob.tryParse(env({'id': 'xyz', 'status': 'done'})), isNull);
    expect(OffsiteJob.tryParse(env({'id': 'abcdef0123456789', 'status': 'paused'})), isNull);
    expect(offsiteJobId(env({'job': '../../x'})), isNull);
  });
}
