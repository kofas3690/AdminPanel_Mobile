import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/history.dart';

/// Answers captured from a real panel 6.6.0 (see test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

MetricsHistory real() => MetricsHistory.tryParse(body('metrics_history_1h'))!;

Map<String, dynamic> small({List<Object?>? points, int step = 60, Map<String, dynamic>? extra}) => {
      'ok': true,
      'server_time': {'epoch': 1000100},
      'data': {
        'range': '1h', 'from': 996500, 'to': 1000100, 'step_seconds': step,
        'points': points ?? [], 'summary': {}, 'available': {}, ...?extra,
      },
    };

void main() {
  group('a real 1 hour answer', () {
    test('parses with its summary, thresholds and collector', () {
      final h = real();
      expect(h.range, '1h');
      expect(h.step, 60);
      expect(h.points.length, greaterThan(40));
      expect(h.points.length, lessThanOrEqualTo(241));
      expect(h.to - h.from, 3600);
      expect(h.serverNow, greaterThan(0));
      expect(h.has('cpu'), isTrue);
      expect(h.summary['cpu']!.min, lessThanOrEqualTo(h.summary['cpu']!.avg));
      expect(h.summary['cpu']!.avg, lessThanOrEqualTo(h.summary['cpu']!.max));
      expect(h.thresholds['disk']!.warning, 85);
      expect(h.thresholds['disk']!.critical, 95);
      expect(h.thresholds['mem']!.warning, 90);
      expect(h.thresholds['mem']!.critical, isNull);
      expect(h.thresholds.containsKey('cpu'), isFalse);
      expect(h.collectorStale, isFalse);
      expect(h.samplesWithErrors, 1);
      expect(h.cores, isNotNull);
      expect(h.loadAverage.length, 3);
      expect(h.current['cpu'], isNotNull);
    });
    test('points are in time order', () {
      final t = real().points.map((p) => p.t).toList();
      final sorted = [...t]..sort();
      expect(t, sorted);
    });
    test('the failed temperature reading shows up in its bucket', () {
      expect(real().points.where((p) => p.errors.contains('temp')), isNotEmpty);
    });
    test('the 6 minute hole is a gap: no line is drawn across it', () {
      final h = real();
      final segs = h.segments('cpu');
      expect(segs.length, greaterThanOrEqualTo(2));
      for (var i = 1; i < segs.length; i++) {
        expect(segs[i].first.t - segs[i - 1].last.t, greaterThan(2 * h.step));
      }
      for (final s in segs) {
        for (var i = 1; i < s.length; i++) { expect(s[i].t - s[i - 1].t, lessThanOrEqualTo(2 * h.step)); }
      }
    });
    test('a metric that stops partway ends its run and is not zero-filled', () {
      final h = real();
      final tempSegs = h.segments('temp');
      expect(tempSegs, isNotEmpty);
      final total = tempSegs.fold<int>(0, (a, s) => a + s.length);
      expect(total, lessThan(h.points.length));
      expect(tempSegs.first.first.t, greaterThan(h.points.first.t)); // older readings have none, they are not shown as 0
      for (final s in tempSegs) { for (final p in s) { expect(p['temp'], isNotNull); } }
    });
    test('the disk moves by a measurable amount per day only with 6 hours of data', () {
      expect(real().perDay('disk'), isNull); // one hour is too little to say "per day"
    });
    test('alert level follows the panel thresholds', () {
      final h = real();
      expect(h.level('disk', 50), isNull);
      expect(h.level('disk', 85), 'warning');
      expect(h.level('disk', 97), 'critical');
      expect(h.level('mem', 91), 'warning');
      expect(h.level('cpu', 99), isNull); // no CPU threshold: the app does not invent one
    });
    test('clock skew is panel minus phone', () {
      final h = real();
      expect(h.clockSkew(h.serverNow - 300), 300);
      expect(h.clockSkew(h.serverNow + 300), -300);
    });
  });

  group('a panel that has recorded nothing', () {
    test('is an empty history, not an error', () {
      final h = MetricsHistory.tryParse(body('metrics_history_empty'))!;
      expect(h.isEmpty, isTrue);
      expect(h.has('cpu'), isFalse);
      expect(h.collectorStale, isTrue);
      expect(h.lastSampleAt, isNull);
      expect(h.current['cpu'], isNull);
      expect(h.step, 360);
      expect(h.coverage, 0);
    });
  });

  group('tolerant parsing', () {
    test('the 422 error answer is not a history', () {
      expect(MetricsHistory.tryParse(body('error_range_422')), isNull);
    });
    test('garbage is not a history', () {
      for (final x in [null, 5, 'x', <String, dynamic>{}, {'ok': true}, {'ok': true, 'data': {'from': 5, 'to': 1, 'step_seconds': 60}}, {'ok': true, 'data': {'from': 1, 'to': 9, 'step_seconds': 0}}]) {
        expect(MetricsHistory.tryParse(x), isNull, reason: '$x');
      }
    });
    test('unknown keys, string numbers and missing sections are tolerated', () {
      final h = MetricsHistory.tryParse(small(points: [
        {'t': 1000, 'cpu': 5, 'mem': 'x', 'new_metric': 9, 'errors': ['disk', 3]},
        {'t': 'bad', 'cpu': 1},
        'junk',
        {'t': 900, 'cpu': double.nan},
      ], extra: {'host': 'nope', 'thresholds': [], 'coverage': 5, 'unknown_section': {}}))!;
      expect(h.points.map((p) => p.t), [900, 1000]); // sorted, bad rows dropped
      expect(h.points.last['cpu'], 5);
      expect(h.points.last['mem'], isNull);
      expect(h.points.first['cpu'], isNull); // NaN is not a reading
      expect(h.points.last.errors, ['disk']);
      expect(h.cores, isNull);
      expect(h.thresholds, isEmpty);
      expect(h.coverage, 0);
    });
    test('a metric with no summary is unavailable even if listed available', () {
      final h = MetricsHistory.tryParse(small(extra: {'available': {'temp': true}}))!;
      expect(h.has('temp'), isFalse);
    });
    test('the number of points is bounded', () {
      final pts = [for (var i = 0; i < 5000; i++) {'t': 1000 + i, 'cpu': 1}];
      expect(MetricsHistory.tryParse(small(points: pts))!.points.length, maxHistoryPoints);
    });
    test('growth per day needs 6 hours of readings', () {
      final pts = [for (var i = 0; i <= 12; i++) {'t': 1000 + i * 3600, 'disk': 50 + i * 0.5}];
      final h = MetricsHistory.tryParse(small(points: pts, step: 3600))!;
      expect(h.perDay('disk'), closeTo(12.0, 0.001)); // 6 points of 0.5 over 12 hours = 12 per day
    });
  });

  group('formatting', () {
    test('values', () {
      expect(fmtMetric('cpu', 27.4), '27%');
      expect(fmtMetric('cpu', 4.26), '4.3%');
      expect(fmtMetric('mem', 100.0), '100%');
      expect(fmtMetric('load', 0.5), '0.50');
      expect(fmtMetric('temp', 51.6), '52 °C');
      expect(fmtMetric('cpu', null), 'n/a');
    });
    test('axis labels', () {
      expect(axisLabel('24h', DateTime(2026, 11, 19, 9, 5)), '09:05');
      expect(axisLabel('7d', DateTime(2026, 11, 19, 9, 5)), 'Thu 19');
    });
    test('deep links from alerts', () {
      expect(metricFromLink('disk'), 'disk');
      expect(metricFromLink('memory'), 'mem');
      expect(metricFromLink('bogus'), 'all');
      expect(metricFromLink(null), 'all');
    });
    test('every range has a label and a size', () {
      for (final r in historyRanges) { expect(rangeLabels[r], isNotNull); expect(rangeSeconds[r], isNotNull); }
    });
  });

  group('the saved copy used offline', () {
    late Directory dir;
    setUp(() { dir = Directory.systemTemp.createTempSync('hist_test'); });
    tearDown(() { dir.deleteSync(recursive: true); });

    test('round trip keeps the answer and when it was saved', () async {
      final c = HistoryCache(dir: dir);
      await c.save('s1', '1h', body('metrics_history_1h'), now: 12345);
      final got = (await c.load('s1', '1h'))!;
      expect(got.savedAt, 12345);
      expect(got.history.points.length, real().points.length);
      expect(await c.load('s1', '24h'), isNull); // another range is another file
      expect(await c.load('s2', '1h'), isNull); // and another server
    });
    test('deleting a server removes only its files', () async {
      final c = HistoryCache(dir: dir);
      await c.save('s1', '1h', body('metrics_history_1h'));
      await c.save('s1', '24h', body('metrics_history_1h'));
      await c.save('s10', '1h', body('metrics_history_1h'));
      await c.deleteServer('s1');
      expect(await c.load('s1', '1h'), isNull);
      expect(await c.load('s1', '24h'), isNull);
      expect(await c.load('s10', '1h'), isNotNull); // s1 must not match s10
    });
    test('a damaged or oversized file is ignored, never a crash', () async {
      final c = HistoryCache(dir: dir);
      File('${dir.path}/s1__1h.json').writeAsStringSync('{broken');
      expect(await c.load('s1', '1h'), isNull);
      File('${dir.path}/s1__6h.json').writeAsStringSync('[1,2]');
      expect(await c.load('s1', '6h'), isNull);
      await c.save('s1', '7d', {'ok': true, 'data': {'pad': 'x' * (HistoryCache.maxBytes + 10)}});
      expect(File('${dir.path}/s1__7d.json').existsSync(), isFalse);
    });
    test('a folder that cannot be created is silent', () async {
      final f = File('${dir.path}/blocker')..writeAsStringSync('x');
      final c = HistoryCache(dir: Directory('${f.path}/sub')); // a file stands where the folder should be
      await c.save('s1', '1h', body('metrics_history_1h'));
      expect(await c.load('s1', '1h'), isNull);
      await c.deleteServer('s1');
    });
    test('server ids with odd characters cannot escape the folder', () async {
      final c = HistoryCache(dir: dir);
      await c.save('../../x', '1h', body('metrics_history_1h'));
      expect(dir.listSync().length, 1);
      expect(dir.listSync().single.path.startsWith(dir.path), isTrue);
    });
  });
}
