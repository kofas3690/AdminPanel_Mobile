import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/safety.dart';
import 'package:adminpanel_mobile/services_page.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'safety_test.dart' show MemKv, FakeAuth;

/// 0.76.7: an alert about one service opens straight into its sheet (Restart, its memory), not only a filtered list.
/// Each case is its own test, so a sheet left open by one cannot be seen by the next (0.76.10).
UnitInfo unit(String name) => UnitInfo.fromJson({'name': name, 'description': 'd', 'active': 'active', 'sub': 'running', 'file_state': 'enabled'});

Future<void> show(WidgetTester t, {String open = '', String query = ''}) async {
  final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
  await t.runAsync(s.load);
  final g = Guard(safety: s, serverName: 'Web', hostname: 'web-01', fresh: () async => null);
  final c = PanelClient('192.0.2.1:8443', 'AA');
  addTearDown(c.close);
  await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: ServicesPage( // the app's colours, as in main.dart
      client: c, canChange: true, guard: g, initialQuery: query, openUnit: open,
      initialUnits: [unit('cron.service'), unit('polkit.service'), unit('ssh.service')])));
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('from an alert: the service sheet opens at once', (t) async {
    await show(t, open: 'polkit.service', query: 'polkit.service');
    expect(find.text('Recent log lines'), findsOneWidget);
    expect(find.text('Restart'), findsOneWidget);
    // the sheet's title (its large name); the name is also in the search box and the list row behind it
    expect(find.byWidgetPredicate((w) => w is Text && w.data == 'polkit.service' && w.style?.fontSize == 20), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('from an alert about a service that is gone: nothing opens', (t) async {
    await show(t, open: 'gone.service', query: 'gone.service');
    expect(find.text('Recent log lines'), findsNothing); // the filtered list says it is not there
    expect(t.takeException(), isNull);
  });

  testWidgets('opened from the tab: just the list', (t) async {
    await show(t);
    expect(find.text('Recent log lines'), findsNothing);
    expect(find.text('cron.service'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
