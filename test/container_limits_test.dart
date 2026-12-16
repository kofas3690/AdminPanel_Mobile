import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/models.dart';

/// A job's time limit and retries on the phone (panel 7.9.37, app 0.63.0): real answers from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a job stopped by its time limit, with a retry booked', () {
    final l = ContainerList.tryParse(body('containers_joblimits_7937'))!;
    final sc = l.containers.firstWhere((x) => x.name == 'nightly').schedule!;
    expect(sc.timeout, 30);
    expect(sc.retries, 2);
    expect(sc.retryWait, 5);
    expect(sc.timedOut, isTrue);
    expect(sc.retryAt, 'Tue 2026-12-15 03:35:00 UTC');
    expect(sc.timeoutWords, '30 min');
    expect(sc.retriesWords, '2 tries, 5 min apart');
    expect(sc.lastWords, 'Tue 2026-12-15 03:00:00 UTC (timed out: stopped, it took too long)');
    expect(l.containers.firstWhere((x) => x.name == 'jellyfin').schedule, isNull);
  });

  test('set, then none', () {
    final s = ContainerScheduled.tryParse(body('container_joblimits_set_7937'))!;
    expect(s.schedule!.timeout, 60);
    expect(s.schedule!.retries, 3);
    expect(s.schedule!.retryWait, 15);
    expect(s.schedule!.timeoutWords, '1 h');
    expect(s.schedule!.retriesWords, '3 tries, 15 min apart');
    expect(s.container!.name, 'nightly');
    final n = ContainerScheduled.tryParse(body('container_joblimits_none_7937'))!;
    expect(n.schedule!.timeout, 0);
    expect(n.schedule!.retries, 0);
    expect(n.schedule!.retryAt, isEmpty);
    expect(n.schedule!.timeoutWords, 'none');
    expect(n.schedule!.retriesWords, 'none');
  });

  test('a run stopped by its time limit says so', () {
    final r = JobRuns.tryParse(body('container_runs_timeout_7937'))!;
    expect(r.runs.first.timedOut, isTrue);
    expect(r.runs.first.resultWords, 'Timed out (stopped: it took too long)');
    expect(r.runs.first.tone, 'bad');
    expect(r.runs[1].timedOut, isFalse);
    expect(r.runs[1].resultWords, 'Ended well');
  });

  test('an older panel (7.9.27) sends none: nothing is invented', () {
    final l = ContainerList.tryParse(body('containers_list_sched_7927'))!;
    final sc = l.containers.firstWhere((x) => x.schedule != null).schedule!;
    expect(sc.timeout, 0);
    expect(sc.retries, 0);
    expect(sc.timedOut, isFalse);
    expect(sc.retryAt, isEmpty);
  });

  test('odd values are left out', () {
    final sc = ContainerSchedule.tryParse({'calendar': 'daily', 'timeout': 99999, 'retries': 7, 'retry_wait': 5, 'timed_out': true, 'last_ok': true, 'retry_at': 'x'})!;
    expect(sc.timeout, 0);
    expect(sc.retries, 0);
    expect(sc.retryWait, 0);
    expect(sc.timedOut, isFalse, reason: 'timed out only with a failed last run');
    expect(sc.retryAt, isEmpty, reason: 'no retry without retries');
    final one = ContainerSchedule.tryParse({'calendar': 'daily', 'retries': 1, 'retry_wait': 120, 'timeout': 90})!;
    expect(one.retriesWords, '1 try, 2 h after a failed run');
    expect(one.timeoutWords, '1 h 30 min');
  });

  test('a refused Recreate shows its reason once', () {
    const why = 'This container cannot be recreated from the panel, because it has devices. Nothing was changed.';
    const j = RecreateJob(id: 'abcdef0123', title: 'Recreate x', status: 'failed', error: why, lines: ['Recreate x', why, '  ']);
    expect(j.logLines, ['Recreate x', '  ']);
    const d = RecreateJob(id: 'abcdef0123', title: 'Recreate x', status: 'done', lines: ['pulled', 'started']);
    expect(d.logLines, ['pulled', 'started']);
  });

  test('minutes in words', () {
    expect(minutesWords(5), '5 min');
    expect(minutesWords(60), '1 h');
    expect(minutesWords(90), '1 h 30 min');
    expect(minutesWords(1440), '1 day');
    expect(jobTimeouts.first, 0);
    expect(jobTimeouts.last, 1440);
  });

  test('the feature', () {
    expect(Capabilities.tryParse(env({'role': 'admin', 'read_only': false, 'capabilities': {'view': true, 'container_schedule': true}, 'features': {'container_joblimits': true}}))!.feature('container_joblimits'), isTrue);
    expect(Capabilities.tryParse(env({'role': 'admin', 'read_only': false, 'capabilities': {'view': true}, 'features': {}}))!.feature('container_joblimits'), isFalse);
  });
}
