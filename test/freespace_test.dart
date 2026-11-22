import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/freespace.dart';
import 'package:adminpanel_mobile/freespace_page.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/ui.dart';

/// An answer produced by the panel's own 6.27.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

/// Shows the cards on a screen of the given width (a real window size, so the layout really is that narrow) and text scale.
Future<void> showCards(WidgetTester t, FreeSpace d, {double width = 360, double scale = 1.0, VoidCallback? onHistory, Brightness b = Brightness.light}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [FreeSpaceView(data: d, onHistory: onHistory)])),
  ));
  await t.pump(); // not pumpAndSettle: the progress bar of an unknown disk animates for ever
}

void main() {
  group('parsing', () {
    test('the answer from a real panel', () {
      final f = FreeSpace.tryParse(body('freespace_627'))!;
      expect(f.total, 20 * 1024 * 1024 * 1024);
      expect(f.free, 2 * 1024 * 1024 * 1024);
      expect(f.percent, 90.0);
      expect(f.ideas.map((i) => i.id).toList(), ['apt_cache', 'unused_packages', 'journal', 'grow_root']);
      final u = f.ideas.firstWhere((i) => i.id == 'unused_packages');
      expect(u.available, isTrue);
      expect(u.examples.first, 'linux-image-6.8.0-20-generic');
      expect(f.ideas.firstWhere((i) => i.id == 'grow_root').available, isFalse);
      expect(f.removableError, isNull);
    });
    test('only the available ideas count as reclaimable', () {
      final f = FreeSpace.tryParse(body('freespace_627'))!;
      final avail = f.ideas.where((i) => i.available).fold<int>(0, (a, i) => a + i.bytes);
      expect(f.reclaimable, avail);
      expect(f.reclaimable, greaterThan(0));
    });
    test('an odd answer is tolerated, not invented', () {
      expect(FreeSpace.tryParse('nonsense'), isNull);
      expect(FreeSpace.tryParse(env({'disk': {}})), isNull); // no ideas list
      final f = FreeSpace.tryParse(env({
        'disk': {'total': 'x', 'free': null, 'percent': 250},
        'ideas': [
          {'id': 'apt_cache', 'bytes': 'many', 'available': 'yes'}, // wrong types
          {'title': 'no id'}, // dropped
          {'id': 'journal', 'title': 'Journal', 'bytes': 5, 'available': true, 'examples': ['a', 3, 'b']},
        ],
        'removable_error': 'apt could not tell',
      }))!;
      expect(f.total, 0);
      expect(f.percent, 100.0); // clamped
      expect(f.ideas.length, 2);
      expect(f.ideas.first.bytes, 0);
      expect(f.ideas.first.available, isFalse);
      expect(f.ideas.first.title, 'apt_cache'); // falls back to the id
      expect(f.ideas.last.examples, ['a', 'b']);
      expect(f.removableError, 'apt could not tell');
    });
    test('a disk that could not be measured has no percentage', () {
      final f = FreeSpace.tryParse(env({'disk': {'total': 0, 'free': 0, 'used': 0, 'percent': null}, 'ideas': []}))!;
      expect(f.percent, isNull);
      expect(f.ideas, isEmpty);
    });
    test('a capability answer with the feature flag', () {
      final c = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true}, 'features': {'freespace': true}}})!;
      expect(c.feature('freespace'), isTrue);
      final old = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true}, 'features': {}}})!;
      expect(old.feature('freespace'), isFalse);
    });
  });

  group('the cards', () {
    testWidgets('show the disk, every idea and the web-panel note', (t) async {
      final f = FreeSpace.tryParse(body('freespace_627'))!;
      await showCards(t, f);
      expect(find.text('Disk is 90% full'), findsOneWidget);
      expect(find.text('Package cache'), findsOneWidget);
      expect(find.text('Unused packages and old kernels'), findsOneWidget);
      expect(find.text('Cleaning up is done on the web panel'), findsOneWidget);
      expect(find.text('See the disk history'), findsNothing); // only when a chart is offered
      expect(t.takeException(), isNull);
    });
    testWidgets('offer the history button when given one, and call it', (t) async {
      var taps = 0;
      await showCards(t, FreeSpace.tryParse(body('freespace_627'))!, onHistory: () => taps++);
      await t.ensureVisible(find.text('See the disk history'));
      await t.pump();
      await t.tap(find.text('See the disk history'));
      expect(taps, 1);
    });
    for (final w in [320.0, 360.0, 800.0]) {
      for (final s in [1.0, 1.4]) {
        testWidgets('fit a ${w.toInt()} dp wide screen at ${s}x text without overflow', (t) async {
          await showCards(t, FreeSpace.tryParse(body('freespace_627'))!, width: w, scale: s);
          expect(t.takeException(), isNull);
        });
      }
    }
    testWidgets('work in the dark theme and with nothing to give back', (t) async {
      await showCards(t, const FreeSpace(total: 100, free: 90, used: 10, percent: 10.0), b: Brightness.dark);
      expect(find.text('Disk is 10% full'), findsOneWidget);
      expect(find.textContaining('could be given back'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('an unknown disk reading says so', (t) async {
      await showCards(t, const FreeSpace());
      expect(find.text('Disk'), findsOneWidget);
      expect(find.text('unknown'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
