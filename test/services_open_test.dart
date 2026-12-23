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
UnitInfo unit(String name) => UnitInfo.fromJson({'name': name, 'description': 'd', 'active': 'active', 'sub': 'running', 'file_state': 'enabled'});

void main() {
  late Guard g;
  late PanelClient c;
  Future<void> show(WidgetTester t, {String open = '', String query = ''}) => t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: ServicesPage(
      key: UniqueKey(), client: c, canChange: true, guard: g, initialQuery: query, openUnit: open,
      initialUnits: [unit('cron.service'), unit('polkit.service'), unit('ssh.service')])));

  setUp(() {});

  testWidgets('from an alert: the service sheet opens at once', (t) async {
    final s = Safety(PairingStore(kv: MemKv()), auth: FakeAuth());
    await t.runAsync(s.load);
    g = Guard(safety: s, serverName: 'Web', hostname: 'web-01', fresh: () async => null);
    c = PanelClient('192.0.2.1:8443', 'AA');
    await show(t, open: 'polkit.service', query: 'polkit.service');
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Recent log lines'), findsOneWidget);
    expect(find.text('Restart'), findsOneWidget);
    // the sheet's title (its large name); the name is also in the search box and the list row behind it
    expect(find.byWidgetPredicate((w) => w is Text && w.data == 'polkit.service' && w.style?.fontSize == 20), findsOneWidget);

    await show(t, open: 'gone.service', query: 'gone.service');
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Recent log lines'), findsNothing); // not there: the list says so, nothing opens

    await show(t);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Recent log lines'), findsNothing); // opened from the tab: just the list
    expect(find.text('cron.service'), findsOneWidget);
    expect(t.takeException(), isNull);
    c.close();
  });
}
