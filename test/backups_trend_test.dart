import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/backups.dart';
import 'package:adminpanel_mobile/backups_page.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Answers produced by the panel's own 6.29.0 code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
const mb = 1024 * 1024;

Future<void> showWidget(WidgetTester t, Widget w, {double width = 360, double scale = 1.0, Brightness b = Brightness.light}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [w])),
  ));
  await t.pump();
}

void main() {
  group('parsing', () {
    test('a backup that suddenly became five times bigger', () {
      final o = BackupOverview.tryParse(body('backups_jump_629'))!;
      expect(o.trend.length, 4);
      expect(o.trend.map((p) => p.size ~/ mb).toList(), [105, 108, 110, 601]);
      expect(o.growth!.jumped, isTrue);
      expect(o.growth!.ratio, 5.6);
      expect(o.growth!.typical ~/ mb, 108);
      expect(o.config.leftOutStandard, contains('.vscode-server'));
      expect(o.config.leftOutChosen, ['/home/kofi/Downloads']);
      expect(o.config.hasLeftOut, isTrue);
    });
    test('steady sizes do not raise the flag', () {
      final o = BackupOverview.tryParse(body('backups_steady_629'))!;
      expect(o.growth!.jumped, isFalse);
      expect(o.config.leftOutChosen, isEmpty);
      expect(o.config.leftOutStandard, isNotEmpty);
    });
    test('an older panel has none of it, and that is fine', () {
      final o = BackupOverview.tryParse(body('backups_idle'))!;
      expect(o.trend, isEmpty);
      expect(o.growth, isNull);
      expect(o.config.hasLeftOut, isFalse);
    });
    test('odd data is tolerated, not invented', () {
      final o = BackupOverview.tryParse(env({
        'state': 'idle',
        'config': {'left_out': {'standard': 'nope', 'chosen': ['/a', 3, '', '/b']}},
        'size_trend': {'points': [{'t': 1, 'size': 5}, {'size': 'x'}, 'junk', {'t': 'y', 'size': 7}, {'t': 2, 'size': -4}], 'growth': {'newest': 5, 'jumped': 'yes'}},
      }))!;
      expect(o.config.leftOutStandard, isEmpty);
      expect(o.config.leftOutChosen, ['/a', '/b']);
      expect(o.trend.map((p) => p.size).toList(), [5, 7]);
      expect(o.trend.last.t, 0); // a bad time is 0, not a guess
      expect(o.growth, isNull); // no typical size: no claim
      final g = BackupOverview.tryParse(env({'state': 'idle', 'size_trend': {'points': [], 'growth': {'newest': 9, 'typical': 3, 'ratio': 'x', 'jumped': 'yes'}}}))!.growth!;
      expect(g.ratio, isNull);
      expect(g.jumped, isFalse); // only a real true counts
    });
    test('the number of points is bounded', () {
      final pts = [for (var i = 0; i < 500; i++) {'t': i, 'size': 10}];
      expect(BackupOverview.tryParse(env({'state': 'idle', 'size_trend': {'points': pts}}))!.trend.length, 20);
    });
  });

  group('the cards', () {
    testWidgets('warn when the newest backup jumped', (t) async {
      final o = BackupOverview.tryParse(body('backups_jump_629'))!;
      await showWidget(t, BackupSizeCard(trend: o.trend, growth: o.growth));
      expect(find.textContaining('bigger than usual'), findsOneWidget);
      expect(find.textContaining('5.6 times'), findsOneWidget);
      expect(find.textContaining('Last 4 backups'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('stay quiet for steady sizes', (t) async {
      final o = BackupOverview.tryParse(body('backups_steady_629'))!;
      await showWidget(t, BackupSizeCard(trend: o.trend, growth: o.growth));
      expect(find.textContaining('bigger than usual'), findsNothing);
      expect(find.textContaining('Last 3 backups'), findsOneWidget);
    });
    testWidgets('list what is left out', (t) async {
      final o = BackupOverview.tryParse(body('backups_jump_629'))!;
      await showWidget(t, BackupLeftOutCard(config: o.config));
      expect(find.textContaining('.vscode-server'), findsOneWidget);
      expect(find.text('/home/kofi/Downloads'), findsOneWidget);
      expect(find.text('Chosen on the web panel'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('only the standard list when nothing was chosen', (t) async {
      await showWidget(t, const BackupLeftOutCard(config: BackupConfig(leftOutStandard: ['.cache'])));
      expect(find.text('Chosen on the web panel'), findsNothing);
      expect(find.text('.cache'), findsOneWidget);
    });
    for (final w in [320.0, 360.0, 800.0]) {
      for (final s in [1.0, 1.4]) {
        testWidgets('fit ${w.toInt()} dp at ${s}x text without overflow, light and dark', (t) async {
          final o = BackupOverview.tryParse(body('backups_jump_629'))!;
          for (final b in [Brightness.light, Brightness.dark]) {
            await showWidget(t, Column(children: [BackupLeftOutCard(config: o.config), BackupSizeCard(trend: o.trend, growth: o.growth)]), width: w, scale: s, b: b);
            expect(t.takeException(), isNull);
          }
        });
      }
    }
    testWidgets('a single huge copy and a zero-size edge draw without error', (t) async {
      await showWidget(t, const BackupSizeCard(trend: [SizePoint(1, 1), SizePoint(2, 1 << 40)], growth: SizeGrowth(newest: 1 << 40, typical: 1, ratio: null, jumped: true)));
      expect(find.textContaining('much bigger than usual'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
