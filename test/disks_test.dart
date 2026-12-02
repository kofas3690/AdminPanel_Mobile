import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/disks.dart';

/// Disk health on the phone (panel 6.55.0, app 0.42.0): a real answer from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real reading: worst disk first', () {
    final r = DiskReport.tryParse(body('disks_655'))!;
    expect(r.checked, 1795740000);
    expect(r.installed, isTrue);
    expect([for (final d in r.disks) d.device], ['sda', 'nvme0n1', 'sdb', 'sdc']);
    expect(r.headline, '1 disk is failing');
    final n = r.disks[1];
    expect(n.kindWord, 'NVMe SSD');
    expect(n.temp, 41);
    expect(n.wear, 7);
    expect(n.word, 'Healthy');
    expect(n.age, '5321 h (about 7 months)');
    expect(r.disks[0].reasons.first, contains('failing its own health check'));
  });

  test('headlines', () {
    expect(DiskReport.tryParse(env({'checked': null, 'disks': []}))!.headline, 'No reading yet');
    expect(DiskReport.tryParse(env({'checked': 1, 'installed': false, 'disks': []}))!.headline, 'smartmontools is not installed');
    expect(DiskReport.tryParse(env({'checked': 1, 'installed': true, 'disks': [{'device': 'sda', 'status': 'warning'}, {'device': 'sdb', 'status': 'warning'}]}))!.headline, '2 disks show warning signs');
    expect(DiskReport.tryParse(env({'checked': 1, 'installed': true, 'disks': [{'device': 'vda', 'status': 'unavailable'}]}))!.headline, 'No disk here reports SMART');
    expect(DiskReport.tryParse(env({'checked': 1, 'installed': true, 'disks': [{'device': 'sda', 'status': 'ok'}]}))!.headline, 'All disks with SMART are healthy');
  });

  test('odd values become unknown, never invented', () {
    final d = DiskHealth.tryParse({'device': 'sdx', 'kind': 'floppy', 'status': 'melting', 'temp': 'hot', 'hours': -1, 'wear': 999, 'size': 'big', 'reasons': ['ok', 7, null]})!;
    expect(d.kind, 'disk');
    expect(d.status, 'unavailable');
    expect(d.word, 'No SMART');
    expect([d.temp, d.hours, d.wear], [null, null, null]);
    expect(d.size, 0);
    expect(d.reasons, ['ok']);
    expect(d.age, isNull);
    expect(DiskHealth.tryParse({'model': 'no device'}), isNull);
    expect(DiskReport.tryParse(env({'disks': 'nope'})), isNull);
  });

  test('a disk alert opens the screen', () {
    // Windows line endings (git's core.autocrlf) must not matter
    final src = File('lib/dashboard_page.dart').readAsStringSync().replaceAll('\r\n', '\n');
    expect(src, contains("case 'disks':\n        if (_canDisks) _openDisks();"));
  });
}
