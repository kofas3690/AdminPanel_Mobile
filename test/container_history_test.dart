import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/container_history_view.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/models.dart';

/// A container's history and schedule on the phone (panel 7.9.27, app 0.58.0): real answers from the panel's own code.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('history', () {
    test('an hour: a reading a minute, the gap is a break, the limit and the peaks', () {
      final h = ContainerHistory.tryParse(body('container_history_1h_7927'))!;
      expect(h.name, 'jellyfin');
      expect(h.range, '1h');
      expect(h.step, 60);
      expect(h.points.length, 54);
      expect(h.isEmpty, isFalse);
      expect(h.points.first.cpu, 10.0);
      expect(h.memLimit, 2 * 1024 * 1024 * 1024);
      expect(h.peakMem, 559 * 1024 * 1024);
      expect(h.segments('mem').length, 2, reason: 'five minutes were not recorded: two lines, not one');
      expect(h.points.first.rx, isNull, reason: 'the first reading has no rate');
      expect(h.points[1].rx, 100000.0);
      expect(h.segments('rx').length, 2, reason: 'no rate across the gap');
      expect(rateWords(100000), '100 kB/s');
      expect(rateWords(1500000), '1.5 MB/s');
      expect(rateWords(12), '12 B/s');
    });

    test('seven days are averaged; nothing recorded is an empty answer, not an error', () {
      final w = ContainerHistory.tryParse(body('container_history_7d_7927'))!;
      expect(w.step, 2520);
      expect(w.points.length, lessThanOrEqualTo(3));
      final e = ContainerHistory.tryParse(body('container_history_empty_7927'))!;
      expect(e.points, isEmpty);
      expect(e.isEmpty, isTrue);
      expect(e.peakCpu, isNull);
    });

    test('odd values are left out, never invented', () {
      final h = ContainerHistory.tryParse(env({'name': 'x', 'range': '1h', 'step': 60, 'mem_limit': 0, 'peak': 'no', 'points': [
        {'t': 100, 'cpu': -3, 'mem': 'lots', 'rx': double.nan, 'tx': 5},
        {'t': 100, 'cpu': 1},          // the same time again
        {'t': 50, 'cpu': 1},           // going back in time
        'junk',
        {'cpu': 1},                    // no time
        {'t': 160, 'cpu': 2.5, 'mem': 1024},
      ]}))!;
      expect(h.points.map((p) => p.t), [100, 160]);
      expect(h.points.first.cpu, isNull);
      expect(h.points.first.mem, isNull);
      expect(h.points.first.rx, isNull);
      expect(h.points.first.tx, 5.0);
      expect(h.memLimit, isNull, reason: 'a limit of 0 is no limit');
      expect(ContainerHistory.tryParse(env({'range': '2y', 'step': 60, 'points': []})), isNull);
      expect(ContainerHistory.tryParse(env({'range': '1h', 'step': 0, 'points': []})), isNull);
      expect(ContainerHistory.tryParse({'ok': false}), isNull);
    });
  });

  group('schedule', () {
    test('the list: a waiting job, its words and its next run; an ordinary container has none', () {
      final l = ContainerList.tryParse(body('containers_list_sched_7927'))!;
      final job = l.containers.firstWhere((c) => c.name == 'nightly'), jf = l.containers.firstWhere((c) => c.name == 'jellyfin');
      expect(jf.schedule, isNull);
      expect(jf.word, 'Running');
      final s = job.schedule!;
      expect(s.calendar, '*-*-* 03:00:00');
      expect(s.words, 'every day at 03:00');
      expect(s.next, 'Mon 2026-12-14 03:00:00 UTC');
      expect(s.lastWords, 'Sun 2026-12-13 03:00:00 UTC (ok)');
      expect(job.waiting, isTrue);
      expect(job.word, 'Waiting', reason: 'a job between runs is waiting, not stopped');
      expect(job.tone, 'muted');
    });

    test('the details carry it too', () {
      final d = ContainerDetail.tryParse(body('container_detail_sched_7927'))!;
      expect(d.schedule!.words, 'every day at 03:00');
      expect(d.schedule!.running, isFalse);
    });

    test('words for the shapes the Run form makes; anything else as systemd says it', () {
      expect(scheduleWords('*-*-* *:00:00'), 'every hour');
      expect(scheduleWords('*-*-* *:15:00'), 'every hour at :15');
      expect(scheduleWords('*-*-* 18:30:00'), 'every day at 18:30');
      expect(scheduleWords('Wed *-*-* 04:00:00'), 'every Wednesday at 04:00');
      expect(scheduleWords('Mon..Fri *-*-* 18:00:00'), 'Mon..Fri *-*-* 18:00:00');
      expect(scheduleRe.hasMatch('Mon..Fri 18:00'), isTrue);
      expect(scheduleRe.hasMatch('daily; reboot'), isFalse);
    });

    test('a running job, a failed last run, odd values', () {
      final r = ContainerRow.tryParse({'id': 'a' * 64, 'name': 'job', 'state': 'running',
          'schedule': {'calendar': 'daily', 'running': true, 'last': 'Sun', 'last_ok': false, 'exit_code': 2}})!;
      expect(r.waiting, isFalse);
      expect(r.word, 'Running its job');
      expect(r.schedule!.lastWords, 'Sun (failed, exit code 2)');
      final w = ContainerRow.tryParse({'id': 'b' * 64, 'state': 'exited', 'schedule': {'calendar': 'daily', 'last_ok': false}})!;
      expect(w.tone, 'warn', reason: 'waiting after a failed run');
      expect(ContainerSchedule.tryParse({'calendar': ''}), isNull);
      expect(ContainerSchedule.tryParse('daily'), isNull);
      expect(ContainerSchedule.tryParse({'calendar': 'daily', 'last_ok': 'yes', 'exit_code': '1'})!.lastOk, isNull);
    });

    test('changing it and ending it; a time systemd does not understand is the panel\'s own words', () {
      final set = ContainerScheduled.tryParse(body('container_schedule_set_7927'))!;
      expect(set.schedule!.calendar, 'Mon..Fri 18:00');
      expect(set.container!.name, 'nightly');
      final off = ContainerScheduled.tryParse(body('container_schedule_off_7927'))!;
      expect(off.schedule, isNull);
      expect(off.container!.schedule, isNull);
      final bad = body('container_schedule_bad_7927') as Map;
      expect(ContainerScheduled.tryParse(bad), isNull);
      expect((bad['error'] as Map)['message'], contains('does not understand'));
    });

    test('capabilities: an administrator on a full phone may change it; an older panel says nothing', () {
      final c = Capabilities.tryParse(body('capabilities_container_schedule_7927'))!;
      expect(c.containerSchedule, isTrue);
      expect(c.feature('container_history'), isTrue);
      expect(c.feature('container_schedule'), isTrue);
      final old = Capabilities.tryParse(body('capabilities_admin_phone'))!;
      expect(old.containerSchedule, isFalse);
      expect(old.feature('container_history'), isFalse);
    });
  });

  testWidgets('the charts draw at 320 dp, with a gap and with nothing at all', (t) async {
    final h = ContainerHistory.tryParse(body('container_history_1h_7927'))!;
    for (final d in [h, ContainerHistory('x', '1h', 60, [HistoryPoint(10, cpu: 3)])]) {
      await t.binding.setSurfaceSize(const Size(320, 400));
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 300, height: 140, child: CustomPaint(painter: HistoryPainter(
        segments: [d.segments('cpu'), d.segments('mem')], keys: const ['cpu', 'mem'], colors: const [Color(0xFF2266DD), Color(0xFF22AA55)], yMax: 100, line: 50,
        tMin: d.points.first.t, tMax: d.points.last.t, grid: const Color(0xFF888888), text: const Color(0xFF000000), lineColor: const Color(0xFFDD2222), label: (v) => '${v.round()}%'))))));
      expect(t.takeException(), isNull);
    }
    await t.binding.setSurfaceSize(null);
  });
}
