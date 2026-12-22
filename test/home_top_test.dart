import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/home_look.dart';
import 'package:adminpanel_mobile/performance_page.dart' show gaugeCaption;
import 'package:adminpanel_mobile/ui.dart';

/// Home on a tablet (0.75.9): the health ring beside the dials and tiles when there is room, and tiles that take two lines
/// before cutting a word. And the Performance gauge's line, now under the arc.
const hero = Key('hero'), dials = Key('dials'), side = Key('side');

Future<void> place(WidgetTester t, double width) async {
  // 0.76.1: room for the full 808 dp (the test screen is 800 dp wide by default)
  t.view.physicalSize = const Size(1200, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: SingleChildScrollView(
    child: HomeTop(
      hero: const SizedBox(key: hero, height: 340, width: 260),
      dials: const SizedBox(key: dials, height: 150),
      side: const [SizedBox(key: side, height: 140)],
    ),
  ))))));
}

void main() {
  testWidgets('808 dp (a tablet, the widest a page gets): the ring on the left, everything else beside it', (t) async {
    await place(t, 808);
    final h = t.getRect(find.byKey(hero)), d = t.getRect(find.byKey(dials)), s = t.getRect(find.byKey(side));
    expect(d.left, greaterThan(h.right));
    expect(s.left, greaterThan(h.right));
    expect(d.top, lessThan(h.bottom));                 // side by side, not under it
    expect(s.top, greaterThan(d.bottom));              // the tiles under the dials
  });

  testWidgets('700 dp: the ring on top, the dials beside the tiles', (t) async {
    await place(t, 700);
    final h = t.getRect(find.byKey(hero)), d = t.getRect(find.byKey(dials)), s = t.getRect(find.byKey(side));
    expect(d.top, greaterThan(h.bottom));
    expect(s.left, greaterThan(d.right));
  });

  testWidgets('a phone: one column', (t) async {
    await place(t, 380);
    final h = t.getRect(find.byKey(hero)), d = t.getRect(find.byKey(dials)), s = t.getRect(find.byKey(side));
    expect(d.top, greaterThan(h.bottom));
    expect(s.top, greaterThan(d.bottom));
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('the real Home top fits a tablet without overflow (${b.name}, ${scale}x text)', (t) async {
        t.view.physicalSize = const Size(1280, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        Widget tile(String v, String cap) => StatTile(icon: Icons.backup_rounded, color: Colors.green, value: v, caption: cap, onTap: () {});
        Widget pair(Widget a, Widget c) => Padding(padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: c)])));
        await t.pumpWidget(MaterialApp(
          theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: Scaffold(body: Center(child: SizedBox(width: 808, child: SingleChildScrollView(child: HomeTop(
            hero: HealthHero(score: 100, title: 'All systems healthy', color: Colors.green, note: 'Checked just now', onWhy: () {}),
            dials: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: GaugeTile(percent: 2, label: 'CPU', caption: 'Low', part: GaugePart.cpu)),
              const SizedBox(width: 10),
              Expanded(child: GaugeTile(percent: 50, label: 'Memory', caption: '468 MB of 940 MB', part: GaugePart.mem)),
              const SizedBox(width: 10),
              Expanded(child: GaugeTile(percent: 26, label: 'Disk', caption: '9.9 GB of 39.1 GB', part: GaugePart.disk)),
            ])),
            side: [
              pair(tile('Services', 'Logs, start, stop'), tile('Updates', 'Install, schedule restart')),
              pair(tile('Last backup succeeded 2 hours ago', 'Status and history'), tile('No alerts', 'Open the alert list')),
            ],
          ))))),
        ));
        await t.pump(const Duration(milliseconds: 100));
        expect(t.takeException(), isNull);
        expect(find.text('Install, schedule restart'), findsOneWidget);
        final ring = t.getRect(find.byType(HealthHero)), tiles = t.getRect(find.text('Services'));
        expect(tiles.left, greaterThan(ring.right - 1));   // beside the ring
      });
    }
  }

  test('the line under the Performance gauge says which reading, and from when', () {
    final t = DateTime(2026, 12, 22, 13, 0).millisecondsSinceEpoch ~/ 1000;
    expect(gaugeCaption('In use', t, touched: true), 'In use at 13:00, the moment touched');
    expect(gaugeCaption('Busy', t, touched: false), 'Busy at 13:00, the latest reading');
  });
}
