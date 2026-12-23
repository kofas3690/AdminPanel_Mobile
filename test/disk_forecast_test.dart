import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/disk_forecast.dart';
import 'package:adminpanel_mobile/ui.dart';

/// When the disk would be full (panel 7.9.90, app 0.76.11). The fixtures are answers from the panel's own code
/// (tests/test_disk_forecast.py): a disk filling about 1% a day, and a steady one.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('filling (a real answer)', () {
    final f = DiskForecast.tryParse(body('freespace_forecast_790'))!;
    expect(f.state, 'filling');
    expect(f.filling, isTrue);
    expect(f.daysLeft, closeTo(43, 1.5));
    expect(f.soon, isFalse);
    expect(f.when, startsWith('around '));
    expect(f.points.length, 301);
    expect(f.segments.length, 1);
    expect(f.text, contains('full in about'));
  });

  test('steady (a real answer), and odd answers', () {
    final f = DiskForecast.tryParse(body('freespace_forecast_steady_790'))!;
    expect(f.state, 'steady');
    expect(f.daysLeft, isNull);
    expect(f.when, isNull);
    expect(DiskForecast.tryParse({'ok': true, 'data': {'state': 'filling'}}), isNull);
    final g = DiskForecast.tryParse({'ok': true, 'data': {'state': 'early', 'text': 'Too early', 'points': [[0, 1], 'x', [1], [20000, 2]]}})!;
    expect(g.points.length, 2);
    expect(g.segments.length, 2); // more than 3 hours apart: a gap
    expect(const DiskForecast(state: 'filling', text: '', daysLeft: 5).soon, isTrue);
  });

  for (final b in Brightness.values) {
    testWidgets('the card (${b.name})', (t) async {
      Future<void> show(DiskForecast f) => t.pumpWidget(MaterialApp(
            theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
            home: Scaffold(body: SingleChildScrollView(child: DiskForecastCard(key: UniqueKey(), forecast: f)))));
      await show(DiskForecast.tryParse(body('freespace_forecast_790'))!);
      expect(find.textContaining('Full in about'), findsOneWidget);
      expect(find.textContaining('around '), findsOneWidget);
      expect(find.text('The last week. The dashed line is full.'), findsOneWidget);
      await show(DiskForecast.tryParse(body('freespace_forecast_steady_790'))!);
      expect(find.text('Not filling up'), findsOneWidget);
      await show(const DiskForecast(state: 'early', text: 'Too early to tell.'));
      expect(find.text('Where it is heading'), findsOneWidget);
      expect(find.text('The last week. The dashed line is full.'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
