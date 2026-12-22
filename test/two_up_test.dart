import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Tablet layout for the other screens (0.76.0): cards two by two when there is room.
Future<void> place(WidgetTester t, double width, int n) async {
  // 0.76.1: the test screen is 800 dp wide by default, which squeezed an 808 dp box to 800; give it room
  t.view.physicalSize = const Size(1200, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: SingleChildScrollView(
    child: TwoUp(children: [for (var i = 0; i < n; i++) SizedBox(key: ValueKey('c$i'), height: 100)]),
  ))))));
}

Rect at(WidgetTester t, int i) => t.getRect(find.byKey(ValueKey('c$i')));

void main() {
  testWidgets('a tablet (808 dp): two to a row, the same width', (t) async {
    await place(t, 808, 4);
    expect(at(t, 1).left, greaterThan(at(t, 0).right));
    expect(at(t, 1).top, at(t, 0).top);
    expect(at(t, 2).top, greaterThan(at(t, 0).bottom - 1));
    expect(at(t, 0).width, at(t, 1).width);
    expect(at(t, 0).width, (808 - 12) / 2);
  });

  testWidgets('an odd last card keeps half the width', (t) async {
    await place(t, 808, 3);
    expect(at(t, 2).width, at(t, 0).width);
    expect(at(t, 2).left, at(t, 0).left);
  });

  testWidgets('a phone: one column, full width', (t) async {
    await place(t, 380, 3);
    expect(at(t, 0).width, 380);
    expect(at(t, 1).top, greaterThan(at(t, 0).bottom - 1));
  });

  testWidgets('a single card stays full width on a tablet', (t) async {
    await place(t, 808, 1);
    expect(at(t, 0).width, 808);
  });

  test('the rows a list takes', () {
    expect(TwoUp.rows(7, 808), 4);
    expect(TwoUp.rows(8, 808), 4);
    expect(TwoUp.rows(7, 400), 7);
    expect(TwoUp.rows(1, 808), 1);
    expect(TwoUp.rows(0, 808), 0);
  });

  test('Performance, Services and Backups use it', () {
    expect(File('lib/performance_page.dart').readAsStringSync(), contains('TwoUp(children: ['));
    expect(File('lib/services_page.dart').readAsStringSync(), contains('TwoUp.rows(shown.length'));
    expect(File('lib/backups_page.dart').readAsStringSync(), contains("_section('Overview', _summary(v))"));
  });
}
