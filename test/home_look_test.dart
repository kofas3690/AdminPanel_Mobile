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
            Expanded(child: GaugeTile(percent: 18, label: 'CPU', caption: 'Low', color: Glow.purple)),
            SizedBox(width: 10),
            Expanded(child: GaugeTile(percent: 41.4, label: 'Memory', caption: '3.1 GB\nof 7.6 GB', color: Glow.teal)),
            SizedBox(width: 10),
            Expanded(child: GaugeTile(percent: null, label: 'Disk', caption: '-', color: Glow.ember)),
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
      expect(find.text('18%'), findsOneWidget);
      expect(find.text('41%'), findsOneWidget);   // rounded
      expect(find.text('3.1 GB\nof 7.6 GB'), findsOneWidget);   // on two lines, not cut off
      expect(find.text('-'), findsNWidgets(2));    // the unknown disk: ring and caption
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

  test('a gauge turns to the danger colour when nearly full, and grey when unknown', () {
    const c = AppColors.light;
    expect(GaugeTile.colorFor(c, Glow.teal, 50), Glow.teal);
    expect(GaugeTile.colorFor(c, Glow.teal, 95), c.bad);
    expect(GaugeTile.colorFor(c, Glow.teal, null), c.muted);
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
