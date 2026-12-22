import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/home_look.dart';
import 'package:adminpanel_mobile/ui.dart';

Widget host(Brightness b, VoidCallback onWhy, ValueChanged<int> onTab) => MaterialApp(
      theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
      builder: appBackground,
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Row(children: [LogoTile(null), SizedBox(width: 12), Text('kofi-server')]),
          HealthHero(score: 92, title: 'All systems healthy', color: const Color(0xFF0E7F62), note: 'Checked 5 s ago', onWhy: onWhy),
          const Row(children: [
            Expanded(child: GaugeTile(percent: 18, label: 'CPU', caption: 'Low', part: GaugePart.cpu)),
            SizedBox(width: 10),
            Expanded(child: GaugeTile(percent: 41.4, label: 'Memory', caption: '3.1 GB\nof 7.6 GB', part: GaugePart.mem)),
            SizedBox(width: 10),
            Expanded(child: GaugeTile(percent: null, label: 'Disk', caption: '-', part: GaugePart.disk)),
          ]),
        ]),
        bottomNavigationBar: FloatingNavBar(bar: NavigationBar(
          selectedIndex: 0,
          onDestinationSelected: onTab,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.dns_outlined), label: 'Services'),
            NavigationDestination(icon: Icon(Icons.notifications_none_rounded), label: 'Alerts'),
          ],
        )),
      ),
    );

void main() {
  for (final b in Brightness.values) {
    testWidgets('the new home pieces build and work in the ${b.name} theme', (t) async {
      t.view.physicalSize = const Size(390, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var why = 0;
      var tab = -1;
      await t.pumpWidget(host(b, () => why++, (i) => tab = i));
      expect(find.text('92'), findsOneWidget);
      expect(find.text('Health score'), findsOneWidget);
      expect(find.text('ALL SYSTEMS HEALTHY'), findsOneWidget);
      // 0.73.2: the word sits under the ring, clear of it (inside, a long one ran over the ring)
      final ring = t.getRect(find.descendant(of: find.byType(HealthHero), matching: find.byType(CustomPaint)).first);
      expect(t.getRect(find.text('ALL SYSTEMS HEALTHY')).top, greaterThanOrEqualTo(ring.bottom));
      expect(find.text('Checked 5 s ago'), findsOneWidget);
      expect(find.text('18'), findsOneWidget);   // 0.74.4: the number, with a small % under it
      expect(find.text('41'), findsOneWidget);   // rounded
      expect(find.text('3.1 GB\nof 7.6 GB'), findsOneWidget);   // on two lines, not cut off
      expect(find.text('-'), findsNWidgets(2));    // the unknown disk: dial and caption
      expect(find.text('%'), findsNWidgets(3));
      expect(find.byIcon(Icons.dns_rounded), findsOneWidget);   // no logo: the server icon
      await t.tap(find.text('Why 92? See what lowers it'));
      expect(why, 1);
      await t.tap(find.text('Alerts'));
      expect(tab, 2);
      // the bar floats: it does not reach the screen edges
      final bar = t.getRect(find.byType(NavigationBar));
      expect(bar.left, greaterThan(0));
      // 0.74.2: the tabs keep clear of the pill's round ends, so the chosen tab's bubble is never cut off by the curve
      final pill = t.getRect(find.byType(BackdropFilter));
      expect(bar.left - pill.left, greaterThanOrEqualTo(navInset));
      expect(pill.right - bar.right, greaterThanOrEqualTo(navInset));
      expect(bar.bottom, lessThan(1400));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('pages run on under the floating bar, with room at the end of their lists (0.73.1)', (t) async {
    double room = -1;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(AppColors.dark, Brightness.dark),
      home: Scaffold(
        extendBody: true,
        body: Builder(builder: (context) { room = navRoom(context); return const SizedBox.expand(); }),
        bottomNavigationBar: FloatingNavBar(bar: NavigationBar(destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'More'),
        ])),
      ),
    ));
    expect(room, greaterThanOrEqualTo(64));   // the bar's height at least
    expect(t.takeException(), isNull);
  });

  test('a gauge keeps its own colours, turns red when nearly full, and grey when unknown (0.74.4)', () {
    expect(GaugeTile.colorsFor(GaugePart.cpu, false, 50).$1, const Color(0xFF6D3DF2));
    expect(GaugeTile.colorsFor(GaugePart.mem, true, 50).$2, const Color(0xFF4FE3D0));
    expect(GaugeTile.colorsFor(GaugePart.disk, false, 40).$1, const Color(0xFFD9381E));
    for (final part in GaugePart.values) {
      expect(GaugeTile.colorsFor(part, false, 93).$1, const Color(0xFFC2331A));
      expect(GaugeTile.colorsFor(part, true, 93).$1, const Color(0xFFFF5A3C));
    }
    expect(GaugeTile.colorsFor(GaugePart.cpu, true, null), GaugeTile.colorsFor(GaugePart.disk, true, null));
  });

  test('the dial lights its dots as far as the arc reaches', () {
    expect(DialArcPainter.litDots(0), 0);
    expect(DialArcPainter.litDots(1), DialArcPainter.dots);
    expect(DialArcPainter.litDots(0.5), DialArcPainter.dots ~/ 2);
    expect(DialArcPainter.litDots(0.01), 1);   // the first dot sits at the start
  });

  test('light theme text colours read at 4.5:1 or better on the palest glass (0.73.3)', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
    }
    const c = AppColors.light;
    const palest = Color(0xFFF1EFF6);
    for (final col in [c.ok, c.warn, c.bad, c.brand, c.muted, c.ink]) {
      expect(ratio(col, palest), greaterThanOrEqualTo(4.5), reason: '$col');
    }
    for (final end in const [Color(0xFF5B2BE0), Color(0xFF8257F5)]) {   // the main button's gradient, under white text
      expect(ratio(Colors.white, end), greaterThanOrEqualTo(4.5));
    }
  });

  test('the glass is see-through in both themes', () {
    for (final b in Brightness.values) {
      expect(glassFill(b).a, lessThan(1.0));
      expect(glassEdge(b).a, lessThan(1.0));
    }
  });
}
