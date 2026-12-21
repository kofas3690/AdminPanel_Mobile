import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/history.dart';

/// Answers captured from panel 7.9.54 (tests/test_mobile_containers.py; see test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('disk reads and writes in the history', () {
    final h = MetricsHistory.tryParse(body('metrics_disk_7954'))!;
    expect(h.hasDisk, isTrue);
    expect(h.current['dw'], 2500);
    expect(h.summary['dr']!.max, greaterThan(1500));
    expect(h.segments('dr'), isNotEmpty);
  });

  test('an answer from before 7.9.54 has no disk rates', () {
    final h = MetricsHistory.tryParse(body('metrics_history_1h'))!;
    expect(h.hasDisk, isFalse);
  });

  test('the containers: the 8 busiest, CPU and memory', () {
    final l = ContainerSeriesList.tryParse(body('metrics_containers_7954'))!;
    expect(l.containers.map((c) => c.name).toList(), ['nextcloud', 'postgres', 'jellyfin', 'redis', 'nginx', 'gitea', 'vaultwarden', 'uptime']);
    expect(l.step, 60);
    final nc = l.containers.first;
    expect(nc.points.first['mem'], 1e8);
    expect(nc.max('cpu'), greaterThanOrEqualTo(30));
    expect(nc.last('mem'), isNotNull);
    expect(nc.segments('cpu', l.step), isNotEmpty);
    expect(l.maxOf('mem'), 8e8);
  });

  test('a gap breaks a container line', () {
    final c = ContainerSeriesList.tryParse({'ok': true, 'data': {'step_seconds': 60, 'containers': [
      {'name': 'a', 'points': [[0, 1, 10], [60, 2, null], [600, 3, 30], 'junk', [1]]},
      {'nope': 1},
    ]}})!;
    expect(c.containers.length, 1);
    final a = c.containers.single;
    expect(a.points.length, 3);
    expect(a.segments('cpu', 60).map((s) => s.length), [2, 1]);
    expect(a.segments('mem', 60).map((s) => s.length), [1, 1]);
    expect(c.engine, isTrue);
    expect(ContainerSeriesList.tryParse({'ok': true, 'data': {'containers': 'x'}}), isNull);
  });

  test('words for sizes and container values', () {
    expect(fmtSize(820), '820 B');
    expect(fmtSize(3.2e8), '320 MB');
    expect(fmtSize(1.26e9), '1.3 GB');
    expect(fmtMetric('ctrcpu', 12.34), '12.3 %');
    expect(fmtMetric('ctrcpu', 180.4), '180 %');
    expect(fmtMetric('ctrmem', 5e8), '500 MB');
    expect(fmtMetric('dr', 2000), '2.0 KB/s');
  });
}
