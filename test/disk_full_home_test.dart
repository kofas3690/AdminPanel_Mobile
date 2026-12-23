import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/health.dart';
import 'package:adminpanel_mobile/home_look.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/profiles.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'package:adminpanel_mobile/widget_data.dart';

/// "Full in ~12 days" on Home's disk gauge and the home-screen widget (panel 7.9.91, app 0.76.12). The summary fixture is
/// an answer from the panel's own code (tests/test_disk_forecast.py): a disk about 43 days from full.
Map<String, dynamic> summaryJson() =>
    Map<String, dynamic>.from((jsonDecode(File('test/fixtures/summary_forecast_791.json').readAsStringSync()) as Map)['body'] as Map);

Summary withForecast(Object? f) => Summary.fromJson({...summaryJson(), 'disk_forecast': f});

FleetEntry entry(Summary s) => FleetEntry(ServerProfile(id: 'a', name: 'Web', pairing: Pairing('10.1.2.3:8443', 'AA:BB', 'T', 'u', 'admin', 'p', false)),
    summary: s, health: healthScore(s));

void main() {
  test('the summary carries it (a real answer)', () {
    final s = Summary.fromJson(summaryJson());
    expect(s.diskFullDays, closeTo(43, 1.5));
    expect(s.diskFullWords, isNull); // more than a month away: Home stays as it was
  });

  test('within a month it is said', () {
    expect(withForecast({'state': 'filling', 'days_left': 12.4, 'full_at': 1}).diskFullWords, 'full in ~12 days');
    expect(withForecast({'state': 'filling', 'days_left': 0.4, 'full_at': 1}).diskFullWords, 'full in ~10 hours');
    expect(withForecast({'state': 'filling', 'days_left': 30, 'full_at': 1}).diskFullWords, 'full in ~30 days');
    expect(withForecast({'state': 'filling', 'days_left': 31}).diskFullWords, isNull);
    expect(withForecast({'state': 'steady', 'days_left': null}).diskFullDays, isNull);
    expect(withForecast(null).diskFullDays, isNull); // an older panel
    expect(withForecast({'state': 'filling', 'days_left': 'x'}).diskFullDays, isNull);
    expect(fullInWords(0.02), '1 hour');
    expect(fullInWords(200), '7 months');
  });

  test('the home-screen widget says it instead of the sizes, within a month', () {
    final near = buildWidgetData([entry(withForecast({'state': 'filling', 'days_left': 9.0}))], nowEpoch: 5);
    expect(near['rs_disk_text'], 'Full in 9 days');
    final far = buildWidgetData([entry(Summary.fromJson(summaryJson()))], nowEpoch: 5);
    expect(far['rs_disk_text'], isNot(startsWith('Full')));
  });

  for (final b in Brightness.values) {
    testWidgets('the Home gauge shows it in the warning colour (${b.name})', (t) async {
      await t.pumpWidget(MaterialApp(theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b), home: Scaffold(body: Center(
          child: SizedBox(width: 130, child: GaugeTile(percent: 88, label: 'Disk', caption: '17.6 GB\nof 20 GB', part: GaugePart.disk, note: 'full in ~12 days'))))));
      final note = t.widget<Text>(find.text('full in ~12 days'));
      expect(note.style!.color, (b == Brightness.light ? AppColors.light : AppColors.dark).warn);
      await t.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light, Brightness.light), home: const Scaffold(body: Center(
          child: SizedBox(width: 130, child: GaugeTile(percent: 40, label: 'Disk', caption: '8 GB\nof 20 GB', part: GaugePart.disk))))));
      expect(find.textContaining('full in'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
