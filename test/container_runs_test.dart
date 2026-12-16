import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/containers.dart';
import 'package:adminpanel_mobile/models.dart';

/// The runs of a container on a schedule on the phone (panel 7.9.30, app 0.60.0): real answers from the panel's own code.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the runs, newest first, each with how it ended', () {
    final r = JobRuns.tryParse(body('container_runs_7930'))!;
    expect(r.name, 'nightly');
    expect(r.runs.map((x) => x.status), ['running', 'failed', 'ok']);
    expect(r.failedCount, 1);
    expect(r.runs[0].resultWords, 'Running now');
    expect(r.runs[0].tone, 'warn');
    expect(r.runs[1].resultWords, 'Failed (code 2)');
    expect(r.runs[1].tone, 'bad');
    expect(r.runs[2].resultWords, 'Ended well');
    expect(r.runs[2].seconds, 40);
    expect(r.runs[2].lines, 3);
  });

  test('how a failed run is said, and a run whose end is not known', () {
    expect(const JobRun('x', 'failed', signal: 'KILL').resultWords, 'Failed (stopped by KILL)');
    expect(const JobRun('x', 'failed', reason: 'timeout').resultWords, 'Timed out (stopped: it took too long)'); // 0.63.0
    expect(const JobRun('x', 'failed').resultWords, 'Failed');
    expect(const JobRun('x', 'unknown').resultWords, 'Not known');
    expect(const JobRun('x', 'unknown').tone, 'muted');
    expect(durationWords(40), '40 s');
    expect(durationWords(185), '3 min 5 s');
    expect(durationWords(120), '2 min');
    expect(durationWords(7800), '2 h 10 min');
  });

  test('one run: its lines, systemd\'s own marked', () {
    final l = RunLog.tryParse(body('container_runlog_failed_7930'))!;
    expect(l.run!.exitCode, 2);
    expect(l.lines.map((x) => x.systemd), [true, false, true, true]);
    expect(l.lines[1].text, 'error: /data is not mounted');
    expect(l.lines[1].t, greaterThan(1800000000));
    expect(l.cut, 0);
  });

  test('a long run: the last 500 lines, and how many are left out', () {
    final l = RunLog.tryParse(body('container_runlog_long_7930'))!;
    expect(l.lines.length, 500);
    expect(l.lines.last.text, startsWith('line 699 '));
    expect(l.lines.every((x) => x.text.length <= 500), isTrue);
    expect(l.cut, 1700);
  });

  test('errors come back in the panel\'s words', () {
    for (final (name, words) in [('container_runlog_gone_7930', 'older than the journal keeps'), ('container_runs_none_7930', 'does not run on a schedule')]) {
      final b = body(name) as Map;
      expect(RunLog.tryParse(b), isNull);
      expect(JobRuns.tryParse(b), isNull);
      expect((b['error'] as Map)['message'], contains(words));
    }
  });

  test('odd answers are left out, never guessed', () {
    final r = JobRuns.tryParse({'ok': true, 'data': {'name': 'x', 'runs': [
      {'run': 'short', 'status': 'ok'}, {'run': 'a' * 32, 'status': 'maybe'}, 'junk',
      {'run': 'b' * 32, 'status': 'failed', 'start': -5, 'exit_code': 'two', 'lines': 'many'},
    ]}})!;
    expect(r.runs.length, 1);
    expect(r.runs.single.start, 0);
    expect(r.runs.single.exitCode, isNull);
    expect(r.runs.single.lines, 0);
    final l = RunLog.tryParse({'ok': true, 'data': {'lines': [{'t': 'now', 'text': 'a'}, {'text': 5}, 'x'], 'cut': -3}})!;
    expect(l.lines.length, 1);
    expect(l.lines.single.t, 0);
    expect(l.cut, 0);
    expect(l.run, isNull);
  });

  test('capabilities: the feature; an older panel has none', () {
    expect(Capabilities.tryParse(body('capabilities_container_runs_7930'))!.feature('container_runs'), isTrue);
    expect(Capabilities.tryParse(body('capabilities_container_recreate_7928'))!.feature('container_runs'), isFalse);
  });
}
