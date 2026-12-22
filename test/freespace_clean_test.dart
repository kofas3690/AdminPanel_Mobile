import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/freespace.dart';
import 'package:adminpanel_mobile/freespace_page.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Safe clean-ups from the phone (panel 7.9.81, app 0.75.8). The fixtures are answers from the panel's own code
/// (tests/test_disk_space.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the new ideas, and which ones this phone may clean (a real answer)', () {
    final f = FreeSpace.tryParse(body('freespace_781'))!;
    final by = {for (final i in f.ideas) i.id: i};
    expect(by['kits']!.cleanable, isTrue);
    expect(by['apt_cache']!.cleanable, isTrue);
    expect(by['old_snaps']!.available, isTrue);
    expect(by['old_snaps']!.cleanable, isFalse);          // removing snaps stays on the web
    expect(by['unused_packages']!.cleanable, isFalse);
    expect(by['grow_root']!.cleanable, isFalse);
  });

  test('the phone offers only caches and reports, whatever the panel says', () {
    FreeSpaceIdea? i(String id, {bool avail = true}) => FreeSpaceIdea.tryParse({'id': id, 'title': id, 'available': avail, 'cleanable': true, 'bytes': 1});
    expect(i('kits')!.cleanable, isTrue);
    expect(i('crash')!.cleanable, isTrue);
    expect(i('unused_packages')!.cleanable, isFalse);
    expect(i('grow_root')!.cleanable, isFalse);
    expect(i('kits', avail: false)!.cleanable, isFalse);  // nothing to clean
  });

  test('the answer after a clean-up (a real answer)', () {
    final r = FreeSpaceCleaned.tryParse(body('freespace_clean_781'))!;
    expect(r.result, 'Removed 2 unpacked update kits.');
    expect(r.freedBytes, 500 * 1024 * 1024);
    expect(FreeSpaceCleaned.tryParse({'ok': true, 'data': {}}), isNull);
  });

  test('the capability', () {
    final c = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true, 'freespace_clean': true}, 'features': {'freespace_clean': true}}})!;
    expect(c.freespaceClean, isTrue);
  });

  for (final b in Brightness.values) {
    testWidgets('a Clean up button on the safe ones, only when this phone may (${b.name})', (t) async {
      final f = FreeSpace.tryParse(body('freespace_781'))!;
      final tapped = <String>[];
      Future<void> show(void Function(FreeSpaceIdea)? onClean, {String? cleaning}) => t.pumpWidget(MaterialApp(
            theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
            home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [FreeSpaceView(data: f, onClean: onClean, cleaning: cleaning)])),
          ));
      await show((i) => tapped.add(i.id));
      await t.pump();
      expect(find.textContaining('Clean up '), findsNWidgets(2));            // the kits and the package cache
      expect(find.text('The rest is done on the web panel'), findsOneWidget);
      await t.tap(find.textContaining('Clean up ').first);
      expect(tapped.length, 1);
      await show((i) => tapped.add(i.id), cleaning: 'kits');
      await t.pump();
      expect(find.text('Cleaning...'), findsOneWidget);
      await show(null);
      await t.pump();
      expect(find.textContaining('Clean up '), findsNothing);
      expect(find.text('Cleaning up is done on the web panel'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
