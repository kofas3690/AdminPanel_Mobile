import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/health.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/profiles.dart';
import 'package:adminpanel_mobile/widget_data.dart';

Summary sum({int critical = 0, int warning = 0}) => Summary(
      hostname: 'secret-host', os: 'Ubuntu', role: 'admin', uptime: 100, cpu: 10, mem: Usage(50, 1, 2), disk: Usage(40, 1, 2),
      critical: critical, warning: warning, alerts: const [], alertsKnown: true, rebootRequired: false, readOnly: false, backupLine: 'Last backup succeeded',
    );

ServerProfile prof(String id, {String? name}) => ServerProfile(id: id, name: name ?? id, pairing: Pairing('10.1.2.3:8443', 'AA:BB', 'SECRET-TOKEN', 'u', 'admin', 'p', false));
FleetEntry up(String id, Summary s, {String? name}) => FleetEntry(prof(id, name: name), summary: s, health: healthScore(s));
FleetEntry down(String id) => FleetEntry(prof(id), problem: 'offline');

void main() {
  test('counts: healthy, warning, offline and active alerts', () {
    final c = widgetCounts([up('a', sum()), up('b', sum(critical: 1, warning: 1)), down('c')]);
    expect(c.total, 3);
    expect(c.healthy, 1);
    expect(c.warning, 1);
    expect(c.offline, 1);
    expect(c.alerts, 2); // only reachable servers can report alerts
  });

  test('the health widget follows the chosen server, else the first', () {
    final l = [up('a', sum()), up('b', sum(critical: 1))];
    final b = buildWidgetData(l, activeId: 'b', nowEpoch: 5);
    expect(b['hw_name'], 'b');
    expect(b['hw_score'], '75');
    expect(b['hw_level'], 'warning');
    expect(buildWidgetData(l, activeId: 'zzz', nowEpoch: 5)['hw_name'], 'a');
    expect(buildWidgetData(l, nowEpoch: 5)['hw_score'], '100');
  });

  test('an unreachable server shows as offline with no score', () {
    final d = buildWidgetData([down('a')], activeId: 'a', nowEpoch: 9);
    expect(d['hw_level'], 'offline');
    expect(d['hw_score'], '-1');
    expect(d['fl_offline'], '1');
    expect(d['fl_time'], '9');
  });

  test('no servers gives the empty state', () {
    final d = buildWidgetData(const [], nowEpoch: 3);
    expect(d['hw_level'], 'none');
    expect(d['fl_total'], '0');
  });

  test('long names are cut', () {
    final d = buildWidgetData([up('a', sum(), name: 'x' * 60)], nowEpoch: 1);
    expect(d['hw_name']!.length, 24);
  });

  test('nothing secret ever reaches the widget', () {
    final d = buildWidgetData([up('a', sum(critical: 1)), down('b')], activeId: 'a', nowEpoch: 1);
    final all = d.values.join(' ');
    expect(all, isNot(contains('SECRET-TOKEN')));
    expect(all, isNot(contains('10.1.2.3')));
    expect(all, isNot(contains('secret-host')));
    expect(d.keys.toSet(), {'hw_name', 'hw_score', 'hw_level', 'fl_total', 'fl_healthy', 'fl_warning', 'fl_offline', 'fl_alerts', 'fl_time'});
    expect(emptyWidgetData.keys.toSet(), d.keys.toSet()); // switching off overwrites every value that was saved
  });
}
