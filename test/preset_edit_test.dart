import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/preset_edit.dart';

Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('splitCommandLine', () {
    test('spaces separate, quotes group', () {
      expect(splitCommandLine('/usr/bin/df -h -x tmpfs').parts, ['/usr/bin/df', '-h', '-x', 'tmpfs']);
      expect(splitCommandLine('/usr/bin/echo "hello world" \'a b\'').parts, ['/usr/bin/echo', 'hello world', 'a b']);
      expect(splitCommandLine('  /a   b  ').parts, ['/a', 'b']);
    });
    test('an empty quoted argument is kept, a backslash escapes', () {
      expect(splitCommandLine('/a "" b').parts, ['/a', '', 'b']);
      expect(splitCommandLine(r'/a x\ y').parts, ['/a', 'x y']);
    });
    test('an open quote is an error and nothing is invented', () {
      final r = splitCommandLine('/a "oops');
      expect(r.error, isNotNull);
      expect(r.parts, isEmpty);
    });
    test('nothing is expanded', () {
      expect(splitCommandLine(r'/bin/x $HOME | rm -rf /').parts, ['/bin/x', r'$HOME', '|', 'rm', '-rf', '/']);
    });
    test('join and split round-trip', () {
      for (final argv in [
        ['/usr/bin/df', '-h'],
        ['/usr/bin/echo', 'hello world', ''],
        ['/usr/bin/echo', 'say "hi"', r'back\slash'],
      ]) {
        expect(splitCommandLine(joinCommandLine(argv)).parts, argv);
      }
    });
  });

  group('ids', () {
    test('slugId', () {
      expect(slugId('Check disk usage'), 'check-disk-usage');
      expect(slugId('  --Hello!! World-- '), 'hello-world');
      expect(slugId('???'), '');
      expect(slugId('a' * 60).length, 40);
      expect(presetIdPattern.hasMatch(slugId('Restart nginx (web)')), isTrue);
    });
    test('freshId avoids the ones in use and stays valid', () {
      expect(freshId('Uptime', const []), 'uptime');
      expect(freshId('Uptime', const ['uptime']), 'uptime-2');
      expect(freshId('Uptime', const ['uptime', 'uptime-2']), 'uptime-3');
      expect(freshId('???', const []), 'preset');
      final long = freshId('a' * 60, ['a' * 40]);
      expect(long.length <= 40 && presetIdPattern.hasMatch(long), isTrue);
    });
  });

  group('draftProblem', () {
    test('accepts a good draft', () {
      expect(draftProblem(label: 'Disk', command: '/usr/bin/df -h', timeoutText: '10'), isNull);
    });
    test('says what is wrong', () {
      expect(draftProblem(label: ' ', command: '/usr/bin/df', timeoutText: '10'), contains('name'));
      expect(draftProblem(label: 'x', command: '', timeoutText: '10'), contains('command'));
      expect(draftProblem(label: 'x', command: 'df -h', timeoutText: '10'), contains('full path'));
      expect(draftProblem(label: 'x', command: '/a "b', timeoutText: '10'), contains('quote'));
      expect(draftProblem(label: 'x', command: '/a', timeoutText: '0'), contains('1 to 25'));
      expect(draftProblem(label: 'x', command: '/a', timeoutText: '26'), contains('1 to 25'));
      expect(draftProblem(label: 'x', command: '/a', timeoutText: 'abc'), contains('1 to 25'));
    });
  });

  group('parsing what the panel sends', () {
    final one = {'id': 'disk', 'label': 'Disk', 'description': 'd', 'kind': 'safe', 'argv': ['/usr/bin/df', '-h'], 'timeout': 10, 'note': '', 'admin_only': true};
    test('a full answer', () {
      final m = ManagedPresets.tryParse(env({'presets': [one], 'skipped': 2, 'max': 20, 'max_seconds': 25}))!;
      expect(m.presets.single.argv, ['/usr/bin/df', '-h']);
      expect(m.presets.single.adminOnly, isTrue);
      expect(m.skipped, 2);
      expect(m.max, 20);
    });
    test('odd entries are dropped, odd fields become safe defaults', () {
      final m = ManagedPresets.tryParse(env({'presets': [
        one, 'junk', {'id': ''}, {'id': 'x', 'argv': []}, {'id': 'y', 'argv': 'df'},
        {'id': 'z', 'label': '', 'argv': ['/a', 3, null], 'kind': 'weird', 'timeout': 999},
      ]}))!;
      expect(m.presets.map((p) => p.id), ['disk', 'z']);
      final z = m.presets.last;
      expect(z.label, 'z');
      expect(z.argv, ['/a']);
      expect(z.kind, 'changes'); // anything unknown counts as "changes things"
      expect(z.timeout, 25);
    });
    test('not a presets answer', () {
      expect(ManagedPresets.tryParse(null), isNull);
      expect(ManagedPresets.tryParse({'ok': false}), isNull);
      expect(ManagedPresets.tryParse(env({'presets': 'no'})), isNull);
    });
    test('toJson sends exactly the panel fields', () {
      final p = ManagedPreset.tryParse(one)!;
      expect(p.toJson(), one);
      expect(p.copyWith(label: 'New').toJson()['id'], 'disk');
    });
  });

  group('capabilities', () {
    test('presets_edit is false unless the panel says true', () {
      final no = Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true, 'presets_run': true}, 'features': {'presets_edit': true}}))!;
      expect(no.presetsEdit, isFalse);
      expect(no.feature('presets_edit'), isTrue);
      final yes = Capabilities.tryParse(env({'api_version': 1, 'capabilities': {'view': true, 'presets_edit': true}, 'features': {'presets_edit': true}}))!;
      expect(yes.presetsEdit, isTrue);
    });
  });
}
