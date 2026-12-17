import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/history.dart';

/// Answers captured from panel 7.9.45 (tests/test_mobile_dashboard.py; see test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('30 days: 3-hour points, with network', () {
    final h = MetricsHistory.tryParse(body('metrics_30d_7945'))!;
    expect(h.range, '30d');
    expect(h.step, 10800);
    expect(h.points.length, lessThanOrEqualTo(241));
    expect(h.hasNet, isTrue);
    expect(h.summary['rx']!.avg, greaterThan(1500));
    expect(h.points.last['tx'], 300);
    expect(h.current['tx'], 300);
    expect(h.has('cpu'), isTrue);
    expect(h.segments('rx'), isNotEmpty);
  });

  test('a zoomed window', () {
    final h = MetricsHistory.tryParse(body('metrics_window_7945'))!;
    expect(h.range, 'window');
    expect(h.to - h.from, 3600);
    expect(h.step, 60);
    expect(h.points.every((p) => p.t > h.from - 60 && p.t <= h.to), isTrue);
  });

  test('an answer from before 7.9.45 has no network', () {
    final h = MetricsHistory.tryParse(body('metrics_history_1h'))!;
    expect(h.hasNet, isFalse);
    expect(h.available['rx'], isFalse);
  });

  test('the monitors: points [t, ok, ms], failures, uptime', () {
    final l = MonitorSeriesList.tryParse(body('metrics_monitors_7945'))!;
    expect(l.step, 90);
    expect(l.monitors.map((m) => m.name), ['Web']);
    final m = l.monitors.single;
    expect(m.kind, 'http');
    expect(m.points.last['ms'], 120.0);
    expect(m.failures(), isNotEmpty);
    expect(m.failures().first.$2, greaterThan(0));
    expect(m.uptime, lessThan(100));
    expect(m.stat!.avg, 120.0);
    expect(m.segments(l.step), isNotEmpty);
  });

  test('a failed bucket with no response time breaks the line', () {
    final l = MonitorSeriesList.tryParse({'ok': true, 'data': {'from': 0, 'to': 600, 'step_seconds': 60, 'monitors': [
      {'id': 'a', 'name': 'A', 'kind': 'tcp', 'status': 'down', 'points': [[0, 1, 10], [60, 0, null], [120, 1, 12], [600, 1, 9], 'junk', [1]]},
    ]}})!;
    final m = l.monitors.single;
    expect(m.points.length, 4);
    expect(m.segments(60).map((s) => s.length), [1, 1, 1]); // the failure, and the hole after 120, end a run
    expect(m.failures(), [(60, 1.0)]);
    expect(m.uptime, 75);
  });

  test('odd answers are not monitors', () {
    expect(MonitorSeriesList.tryParse({'ok': true, 'data': {'monitors': 'x'}}), isNull);
    expect(MonitorSeriesList.tryParse(null), isNull);
  });

  test('words for rates, response times and moments', () {
    expect(fmtRate(820), '820 B/s');
    expect(fmtRate(14200), '14 KB/s');
    expect(fmtRate(3200000), '3.2 MB/s');
    expect(fmtMetric('ms', 85.4), '85 ms');
    expect(fmtMetric('ms', 1520), '1.5 s');
    expect(fmtMetric('rx', 2000), '2.0 KB/s');
    final t = DateTime(2026, 12, 15, 9, 5);
    expect(axisLabel('30d', t), '15 Dec');
    expect(axisLabelSpan(3600, t), '09:05');
    expect(axisLabelSpan(4 * 86400, t), 'Tue 15');
    expect(momentLabel(3600, t), '09:05');
    expect(momentLabel(7 * 86400, t), 'Tue 15 09:05');
    expect(dashboardRanges.last, '30d');
    expect(rangeSeconds['30d'], 30 * 86400);
  });
}
