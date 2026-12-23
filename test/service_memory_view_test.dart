import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/api.dart';
import 'package:adminpanel_mobile/service_memory.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Each service's memory on the Services screen (panel 7.9.88, app 0.76.5). The fixtures are answers from the panel's
/// own code (tests/test_service_memory_view.py): a leak, a steady service and one that stopped for a while.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];

void main() {
  test('the list, by service name (a real answer)', () {
    final m = ServiceMemory.listFrom(body('service_memory_788'));
    expect(m.keys.toList(), ['leaky.service', 'steady.service', 'gappy.service']);
    final l = m['leaky.service']!;
    expect(l.bytes, 1060 * 1024 * 1024);
    expect(l.growing, isTrue);
    expect(l.notable, isTrue);
    expect(l.words, endsWith(', growing'));
    expect(m['steady.service']!.growing, isFalse);
    expect(m['steady.service']!.words, startsWith('300'));
    expect(ServiceMemory.listFrom({'oops': 1}), isEmpty);
    expect(ServiceMemory.listFrom({'services': [{'unit': 'x.service'}, 5]}), isEmpty);
    expect(const ServiceMemory(unit: 'a.service', bytes: 1, share: 0.3).notable, isTrue);
  });

  test('one service over 24 hours (a real answer)', () {
    final h = ServiceMemoryHistory.tryParse(body('service_memory_history_788'))!;
    expect(h.unit, 'leaky.service');
    expect(h.every, 600);
    expect(h.points, isNotEmpty);
    expect(h.growing, isTrue);
    expect(h.last, 1060 * 1024 * 1024);
    expect(h.segments.length, 1);
    expect(h.summary, contains('Growing: '));
    expect(h.summary, contains('as with a leak'));
  });

  test('a gap breaks the line', () {
    final h = ServiceMemoryHistory.tryParse({'unit': 'g.service', 'every': 600, 'points': [[0, 1], [600, 2], [6000, 3], [6600, 4], 'x', [7200]]})!;
    expect(h.points.length, 4);
    expect(h.segments.map((s) => s.length).toList(), [2, 2]);
    expect(h.growing, isFalse);
    expect(h.summary, startsWith('Now '));
    expect(ServiceMemoryHistory.tryParse({'points': []}), isNull);
  });

  for (final b in Brightness.values) {
    testWidgets('the card in a service sheet (${b.name})', (t) async {
      final c = PanelClient('192.0.2.1:8443', 'AA');
      final h = ServiceMemoryHistory.tryParse(body('service_memory_history_788'))!;
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
        home: Scaffold(body: SingleChildScrollView(child: ServiceMemoryCard(client: c, unit: 'leaky.service', initial: h))),
      ));
      expect(find.text('Memory, last 24 hours'), findsOneWidget);
      expect(find.textContaining('Growing: '), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: ServiceMemoryCard(key: UniqueKey(), client: c, unit: 'x.service',
          initial: const ServiceMemoryHistory(unit: 'x.service')))));
      expect(find.text('Memory, last 24 hours'), findsNothing); // no readings: nothing shown
      expect(t.takeException(), isNull);
      c.close();
    });
  }
}
