import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/ui.dart';

/// Shows an empty full-size page inside the app's own builder at the given screen size and returns where the page ended up.
Future<Rect> pageRect(WidgetTester t, Size screen, {ThemeMode mode = ThemeMode.light}) async {
  t.view.physicalSize = screen;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(AppColors.light, Brightness.light),
    darkTheme: buildTheme(AppColors.dark, Brightness.dark),
    themeMode: mode,
    builder: appBackground,
    home: const Scaffold(body: SizedBox.expand(key: Key('page'))),
  ));
  await t.pump();
  final f = find.byKey(const Key('page'));
  return t.getTopLeft(f) & t.getSize(f);
}

void main() {
  testWidgets('a phone keeps the whole screen', (t) async {
    final r = await pageRect(t, const Size(400, 800));
    expect(r.left, 0);
    expect(r.width, 400);
    expect(r.height, 800);
  });

  testWidgets('a phone turned sideways keeps the whole screen', (t) async {
    final r = await pageRect(t, const Size(800, 360));
    expect(r.left, 0);
    expect(r.width, 800);
    expect(r.height, 360);
  });

  testWidgets('a tablet gets a centred page no wider than the limit', (t) async {
    final r = await pageRect(t, const Size(1280, 800));
    expect(r.width, kMaxPageWidth);
    expect(r.left, (1280 - kMaxPageWidth) / 2);
    expect(r.height, 800);
  });

  testWidgets('the same in the dark theme', (t) async {
    final r = await pageRect(t, const Size(1280, 800), mode: ThemeMode.dark);
    expect(r.width, kMaxPageWidth);
    expect(r.left, (1280 - kMaxPageWidth) / 2);
  });

  testWidgets('exactly the limit is not narrowed', (t) async {
    final r = await pageRect(t, const Size(840, 600));
    expect(r.left, 0);
    expect(r.width, 840);
  });
}
