import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'package:adminpanel_mobile/weekly_report.dart';

/// The weekly report on the phone (panel 7.9.94, app 0.76.15). The fixture is an answer from the panel's own code
/// (tests/test_weekly_report_v1.py).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the settings and what it would say (a real answer)', () {
    final r = WeeklyReport.tryParse(body('weekly_report_794'))!;
    expect(r.enabled, isFalse);
    expect(r.day, 0);
    expect(r.hour, 8);
    expect(r.days.first, 'Monday');
    expect(r.channels, ['email']);
    expect(r.last, isNull);
    expect(r.when, 'Off');
    expect(r.text, contains('Weekly report for'));
    expect(r.text, contains('keeps growing'));
    expect(const WeeklyReport(enabled: true, day: 4, hour: 18).when, 'Fridays at 18:00 (server time)');
    expect(WeeklyReport.tryParse({'ok': true, 'data': {'enabled': true}}), isNull);
    expect(WeeklyReport.tryParse({'ok': true, 'data': {'enabled': true, 'day': 9, 'hour': 30}})!.day, 6);
  });

  test('the capability', () {
    final c = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true, 'weekly_report_manage': true}, 'features': {'weekly_report': true}}})!;
    expect(c.weeklyReportManage, isTrue);
    expect(c.feature('weekly_report'), isTrue);
  });

  for (final b in Brightness.values) {
    testWidgets('the page: administrators get the switch, day, hour and Send now (${b.name})', (t) async {
      final c = PanelClient('192.0.2.1:8443', 'AA');
      final r = WeeklyReport.tryParse(body('weekly_report_794'))!;
      Future<void> show(bool manage, WeeklyReport w) => t.pumpWidget(MaterialApp(theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
          home: WeeklyReportPage(key: UniqueKey(), client: c, canManage: manage, onRevoked: () async {}, initial: w)));
      await show(true, const WeeklyReport(enabled: true, day: 4, hour: 18, channels: ['email'], text: 'Weekly report for vm.'));
      expect(find.text('Fridays at 18:00 (server time)'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);
      expect(find.byType(DropdownButton<int>), findsNWidgets(2));
      expect(find.text('Send now'), findsOneWidget);
      expect(find.text('What it would say now'), findsOneWidget);
      await show(false, r);
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Send now'), findsNothing);
      expect(find.textContaining('An administrator on a full phone'), findsOneWidget);
      expect(t.takeException(), isNull);
      c.close();
    });
  }
}
