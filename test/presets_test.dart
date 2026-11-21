import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/presets.dart';
import 'package:adminpanel_mobile/temp_access.dart';

/// Answers produced by the panel's own 6.11.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('capabilities 6.11.0', () {
    test('admin on a full phone', () {
      final c = Capabilities.tryParse(body('capabilities_admin_611'))!;
      expect(c.presetsRun, isTrue);
      expect(c.tempAccess, isTrue);
      expect(c.feature('presets'), isTrue);
      expect(c.feature('temp_access'), isTrue);
    });
    test('operator may run presets but not hand out access', () {
      final c = Capabilities.tryParse(body('capabilities_operator_611'))!;
      expect(c.presetsRun, isTrue);
      expect(c.tempAccess, isFalse);
    });
    test('a read-only phone gets neither', () {
      final c = Capabilities.tryParse(body('capabilities_readonly_611'))!;
      expect(c.presetsRun, isFalse);
      expect(c.tempAccess, isFalse);
    });
    test('an older panel has neither', () {
      final c = Capabilities.tryParse(body('capabilities_admin_phone'))!;
      expect(c.presetsRun, isFalse);
      expect(c.tempAccess, isFalse);
      expect(c.feature('presets'), isFalse);
    });
  });

  group('presets', () {
    test('the list from a real panel', () {
      final o = PresetsOverview.tryParse(body('presets_list'))!;
      expect(o.presets.map((p) => p.id), ['say', 'slow', 'adm']);
      expect(o.maxSeconds, 25);
      final say = o.presets.first;
      expect(say.safe, isTrue);
      expect(say.canRun, isTrue);
      expect(say.timeout, 5);
      expect(o.presets[1].safe, isFalse); // kind "changes"
      expect(o.presets[2].adminOnly, isTrue);
    });
    test('an unknown kind is never treated as safe', () {
      final p = Preset.tryParse({'id': 'x', 'label': 'X', 'kind': 'whatever'})!;
      expect(p.safe, isFalse);
      expect(p.canRun, isFalse);
    });
    test('odd entries are skipped, not guessed', () {
      final o = PresetsOverview.tryParse(env({'presets': [1, null, {'id': ''}, {'label': 'no id'}, {'id': 'ok', 'label': ' '}], 'skipped': 'x'}))!;
      expect(o.presets.length, 1);
      expect(o.presets.first.label, 'ok'); // a blank label falls back to the id
      expect(o.skipped, 0);
    });
    test('a list that is not a list is rejected', () {
      expect(PresetsOverview.tryParse(env({'presets': 'nope'})), isNull);
      expect(PresetsOverview.tryParse({'ok': false}), isNull);
    });
    test('the list is bounded', () {
      final many = [for (var i = 0; i < 500; i++) {'id': 'p$i', 'label': 'P$i'}];
      expect(PresetsOverview.tryParse(env({'presets': many}))!.presets.length, maxPresets);
    });
    test('a successful run', () {
      final r = PresetResult.tryParse(body('presets_run'))!;
      expect(r.ok, isTrue);
      expect(r.code, 0);
      expect(r.output, contains('hello'));
      expect(r.timedOut, isFalse);
    });
    test('a command that timed out is a result, not an error', () {
      final r = PresetResult.tryParse(body('presets_run_failed'))!;
      expect(r.ok, isFalse);
      expect(r.timedOut, isTrue);
      expect(r.output, contains('longer than'));
    });
    test('output is bounded and a missing ok is rejected', () {
      final r = PresetResult.tryParse(env({'id': 'a', 'ok': true, 'code': 0, 'output': 'x' * 9000}))!;
      expect(r.output.length, maxPresetOutput);
      expect(PresetResult.tryParse(env({'id': 'a', 'output': ''})), isNull);
    });
  });

  group('temporary access', () {
    test('nothing active', () {
      final o = TempOverview.tryParse(body('temp_empty'))!;
      expect(o.options, [15, 60, 1440]);
      expect(o.max, 3);
      expect(o.active, isEmpty);
      expect(o.full, isFalse);
    });
    test('a QR waiting to be scanned', () {
      final o = TempOverview.tryParse(body('temp_waiting'))!;
      expect(o.waiting.single.minutes, 60);
      expect(o.waiting.single.codeExpiresIn, inInclusiveRange(1, 600));
    });
    test('an access in use', () {
      final o = TempOverview.tryParse(body('temp_active'))!;
      final a = o.active.single;
      expect(a.name, 'Kwame on call');
      expect(a.secondsLeft, inInclusiveRange(3000, 3600));
      expect(a.by, 'boss');
    });
    test('the limit counts waiting codes too', () {
      final o = TempOverview.tryParse(env({
        'active': [{'id': 'a', 'expires': 5}, {'id': 'b', 'expires': 5}],
        'waiting': [{'name': 'n', 'minutes': 15, 'code_expires_in': 5}], 'max': 3,
      }))!;
      expect(o.full, isTrue);
    });
    test('odd options fall back to the panel defaults', () {
      final o = TempOverview.tryParse(env({'active': [], 'options': ['x', -5, 0]}))!;
      expect(o.options, tempMinutesDefault);
    });
    test('the QR from a real panel parses to a square grid', () {
      final t = TempCreated.tryParse(body('temp_create'))!;
      expect(t.qr.length, inInclusiveRange(21, 177));
      expect(t.qr.every((r) => r.length == t.qr.length), isTrue);
      expect(t.qr.expand((r) => r).where((d) => d).length, greaterThan(50)); // not blank
      expect(t.code, matches(RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')));
      expect(t.minutes, 60);
      expect(t.expiresIn, 600);
    });
    test('a broken grid is refused, so no unscannable code is ever drawn', () {
      expect(TempCreated.parseGrid([[true], [false]]), isNull);
      expect(TempCreated.parseGrid('x'), isNull);
      final ragged = [for (var i = 0; i < 21; i++) List<bool>.filled(i == 3 ? 20 : 21, true)];
      expect(TempCreated.parseGrid(ragged), isNull);
      expect(TempCreated.parseGrid([for (var i = 0; i < 300; i++) List<bool>.filled(300, true)]), isNull);
    });
    test('words for the choices', () {
      expect(tempMinutesWord(15), '15 minutes');
      expect(tempMinutesWord(60), '1 hour');
      expect(tempMinutesWord(1440), '24 hours');
      expect(tempMinutesWord(120), '2 hours');
    });
  });
}
