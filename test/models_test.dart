import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/models.dart';

final fp = 'AB' * 32;

void main() {
  group('PairPayload.parse', () {
    test('accepts what the panel sends', () {
      final p = PairPayload.parse(jsonDecode('{"v":1,"host":"192.168.1.5:8443","fp":"$fp","code":"ABCD-EFGH-JKLM"}'))!;
      expect(p.host, '192.168.1.5:8443');
      expect(p.fingerprint, fp);
      expect(p.code, 'ABCD-EFGH-JKLM');
    });
    test('accepts colons and lower case in the fingerprint', () {
      final colon = List.generate(32, (_) => 'ab').join(':');
      expect(PairPayload.parse({'v': 1, 'host': 'h', 'fp': colon, 'code': 'X'})!.fingerprint, fp);
    });
    test('refuses other QR codes and bad data', () {
      expect(PairPayload.parse('hello'), isNull);
      expect(PairPayload.parse({'v': 2, 'host': 'h', 'fp': fp, 'code': 'X'}), isNull);
      expect(PairPayload.parse({'v': 1, 'host': 'h/evil', 'fp': fp, 'code': 'X'}), isNull);
      expect(PairPayload.parse({'v': 1, 'host': 'h', 'fp': 'short', 'code': 'X'}), isNull);
      expect(PairPayload.parse({'v': 1, 'host': 'h', 'fp': '', 'code': 'X'}), isNull);   // a panel with no certificate cannot be pinned
      expect(PairPayload.parse({'v': 1, 'host': 'h', 'fp': fp, 'code': ' '}), isNull);
    });
  });

  group('certificate pinning', () {
    final der = utf8.encode('pretend certificate');
    final good = sha256.convert(der).toString().toUpperCase();
    test('matches the pinned certificate', () {
      expect(certMatches(der, good), isTrue);
      expect(certMatches(der, good.toLowerCase()), isTrue);
    });
    test('rejects any other certificate', () {
      expect(certMatches(utf8.encode('impostor'), good), isFalse);
      expect(certMatches(der, 'AB' * 32), isFalse);
    });
  });

  group('Summary.fromJson', () {
    test('reads a full summary', () {
      final s = Summary.fromJson({
        'hostname': 'testserver1', 'os': 'Ubuntu', 'uptime': 90061, 'cpu_percent': 12.5,
        'mem': {'total': 8, 'used': 4, 'percent': 50.0}, 'disk': {'total': 10, 'used': 9, 'percent': 90},
        'alerts': {'critical': 1, 'warning': 2, 'top': [{'severity': 'critical', 'title': 'Disk full', 'detail': 'x'}]},
        'backup': {'running': false, 'last': {'ok': false}}, 'reboot': {'required': true},
        'role': 'admin', 'phone': {'id': 'a', 'read_only': true},
      });
      expect(s.hostname, 'testserver1');
      expect(s.mem!.percent, 50);
      expect(s.disk!.percent, 90);
      expect(s.critical, 1);
      expect(s.alerts.single.title, 'Disk full');
      expect(s.backupLine, 'Last backup FAILED');
      expect(s.rebootRequired, isTrue);
      expect(s.readOnly, isTrue);
    });
    test('survives parts the server could not read', () {
      final s = Summary.fromJson({'hostname': null, 'alerts': null, 'backup': null, 'reboot': null, 'mem': null});
      expect(s.hostname, 'server');
      expect(s.alertsKnown, isFalse);
      expect(s.mem, isNull);
      expect(s.backupLine, isNull);
      expect(s.rebootRequired, isFalse);
    });
  });

  test('formatUptime', () {
    expect(formatUptime(90061), '1d 1h');
    expect(formatUptime(3700), '1h 1m');
    expect(formatUptime(120), '2m');
  });

  group('units', () {
    final list = [
      UnitInfo.fromJson({'name': 'nginx.service', 'description': 'A high performance web server', 'active': 'active', 'sub': 'running', 'file_state': 'enabled', 'type': 'service'}),
      UnitInfo.fromJson({'name': 'broken.service', 'description': '', 'active': 'failed', 'sub': 'failed', 'file_state': 'enabled', 'type': 'service'}),
      UnitInfo.fromJson({'name': 'cron.service', 'active': 'inactive', 'sub': 'dead'}),
      UnitInfo.fromJson({'name': 'ssh.socket', 'active': 'active', 'sub': 'listening'}),
    ];
    test('parses and tolerates missing fields', () {
      expect(list[2].description, '');
      expect(list[2].type, 'service');            // worked out from the name
      expect(list[0].running, isTrue);
      expect(list[1].failed, isTrue);
    });
    test('filters and puts failed first', () {
      expect(filterUnits(list, '', UnitFilter.services).map((u) => u.name), ['broken.service', 'cron.service', 'nginx.service']);
      expect(filterUnits(list, '', UnitFilter.failed).map((u) => u.name), ['broken.service']);
      expect(filterUnits(list, '', UnitFilter.all).length, 4);
    });
    test('search covers names and descriptions, and widens past services', () {
      expect(filterUnits(list, 'WEB', UnitFilter.services).map((u) => u.name), ['nginx.service']);
      expect(filterUnits(list, 'ssh', UnitFilter.services).map((u) => u.name), ['ssh.socket']);
    });
    test('risky units are flagged', () {
      expect(isRiskyUnit('nginx.service'), isTrue);
      expect(isRiskyUnit('cron.service'), isFalse);
    });
  });

  group('updates and restart', () {
    test('overview counts security updates and tolerates gaps', () {
      final o = UpdatesOverview.fromJson({
        'packages': [
          {'name': 'openssl', 'suite': 'noble-security', 'new': '3.0.2', 'old': '3.0.1', 'security': true},
          {'name': 'nano', 'suite': 'noble-updates', 'new': '7.3', 'old': '7.2', 'security': false},
          'junk',
        ],
        'cache_age': 120, 'reboot_required': true,
      });
      expect(o.packages.length, 2);
      expect(o.securityCount, 1);
      expect(o.rebootRequired, isTrue);
      expect(UpdatesOverview.fromJson({}).packages, isEmpty);
      expect(UpdatesOverview.fromJson({}).cacheAge, isNull);
    });
    test('job states', () {
      final j = JobState.fromJson({'id': 'a', 'kind': 'upgrade', 'status': 'running', 'returncode': null, 'lines': ['x', 'y'], 'next': 2});
      expect(j.running, isTrue);
      expect(j.finished, isFalse);
      expect(j.lines, ['x', 'y']);
      expect(JobState.fromJson({'status': 'failed', 'returncode': 100}).finished, isTrue);
      expect(JobState.fromJson({'status': 'none'}).running, isFalse);
    });
    test('schedule and reboot info', () {
      final s = ScheduleInfo.fromJson({'scheduled': true, 'epoch': 1800000000, 'mode': 'reboot', 'now': 1799990000});
      expect(s.scheduled, isTrue);
      expect(s.epoch, 1800000000);
      expect(ScheduleInfo.fromJson({'scheduled': false, 'epoch': null}).epoch, isNull);
      final r = RebootInfo.fromJson({'required': true, 'days': 3, 'packages': ['linux-image'], 'kernel_behind': true});
      expect(r.packages, ['linux-image']);
      expect(r.kernelBehind, isTrue);
    });
    test('minutesUntil rounds up', () {
      final now = DateTime(2026, 11, 18, 10, 0, 0);
      expect(minutesUntil(DateTime(2026, 11, 18, 10, 30), now), 30);
      expect(minutesUntil(DateTime(2026, 11, 18, 10, 30, 1), now), 31);
    });
    test('nextAtHour is today when far enough ahead, else tomorrow', () {
      expect(nextAtHour(DateTime(2026, 11, 18, 1, 0), 3), DateTime(2026, 11, 18, 3));
      expect(nextAtHour(DateTime(2026, 11, 18, 2, 58), 3), DateTime(2026, 11, 19, 3));
      expect(nextAtHour(DateTime(2026, 11, 18, 10, 0), 3), DateTime(2026, 11, 19, 3));
      expect(nextAtHour(DateTime(2026, 11, 30, 10, 0), 3), DateTime(2026, 12, 1, 3));
    });
    test('formatting', () {
      expect(formatAge(null), 'never');
      expect(formatAge(30), 'just now');
      expect(formatAge(600), '10 min ago');
      expect(formatAge(7200), '2 h ago');
      expect(formatAge(259200), '3 days ago');
      expect(formatWhen(DateTime(2026, 11, 18, 3, 5)), 'Wed 18 Nov, 03:05');
    });
  });

  test('formatBytes', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(8 * 1024 * 1024 * 1024), '8.0 GB');
    expect(formatBytes(500 * 1024 * 1024 * 1024), '500 GB');
  });
}
