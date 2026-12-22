import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/home_look.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/notifications_page.dart' show alertGroups;
import 'package:adminpanel_mobile/ui.dart';

/// The new look, part 2 (0.74.0): the server list's health rings, the Performance gauge and the alert groups.
void main() {
  test('a server ring is coloured by the same bands as the health words', () {
    const c = AppColors.dark;
    expect(MiniRing.colorFor(c, 92), c.ok);
    expect(MiniRing.colorFor(c, 85), c.ok);
    expect(MiniRing.colorFor(c, 71), c.warn);
    expect(MiniRing.colorFor(c, 40), c.bad);
    expect(MiniRing.colorFor(c, null), c.muted);
  });

  test('the gauge lights blocks for its reading, at least one for anything above zero', () {
    expect(SegmentGaugePainter.lit(0), 0);
    expect(SegmentGaugePainter.lit(-1), 0);
    expect(SegmentGaugePainter.lit(0.001), 1);
    expect(SegmentGaugePainter.lit(0.5), SegmentGaugePainter.segments ~/ 2);
    expect(SegmentGaugePainter.lit(1), SegmentGaugePainter.segments);
    expect(SegmentGaugePainter.lit(3), SegmentGaugePainter.segments);
  });

  test('alerts are grouped as today and earlier, in the order they came, and an empty group is left out', () {
    final now = DateTime(2026, 12, 22, 10, 30);
    final t = now.millisecondsSinceEpoch ~/ 1000;
    AppEvent e(String id, int created) => AppEvent(id: id, type: 'x', severity: 'warning', title: id, created: created);
    final g = alertGroups([e('a', t - 60), e('b', t - 3600), e('c', t - 13 * 3600), e('d', 0)], now);
    expect(g.map((x) => x.$1).toList(), ['TODAY', 'EARLIER']);
    expect(g[0].$2.map((x) => x.id).toList(), ['a', 'b']);
    expect(g[1].$2.map((x) => x.id).toList(), ['c', 'd']);   // before midnight, and one with no time
    expect(alertGroups([e('a', t)], now).map((x) => x.$1).toList(), ['TODAY']);
    expect(alertGroups(const [], now), isEmpty);
  });

  test('liquid glass bar (0.74.1): its words are dark on the light theme and light on the dark one, with a halo', () {
    Color? word(Brightness b, bool selected) => buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b)
        .navigationBarTheme.labelTextStyle!.resolve(selected ? {WidgetState.selected} : <WidgetState>{})!.color;
    expect(word(Brightness.dark, true), Colors.white);
    expect(word(Brightness.light, true), const Color(0xFF18181B));
    expect(word(Brightness.light, false)!.computeLuminance(), lessThan(0.1));
    final style = buildTheme(AppColors.light, Brightness.light).navigationBarTheme.labelTextStyle!.resolve(<WidgetState>{})!;
    expect(style.shadows, isNotEmpty);
  });

  for (final b in Brightness.values) {
    testWidgets('a glass sheet opens with its handle, and a faded list (0.74.5, ${b.name})', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          onPressed: () => showGlassSheet<void>(context, (c) => Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Servers'),
            Flexible(child: fadeEdges(ListView(shrinkWrap: true, children: [for (var i = 0; i < 30; i++) Text('row $i')]))),
            OutlinedButton(style: glassButton(c), onPressed: () {}, child: const Text('Manage')),
          ])),
          child: const Text('open'),
        ))),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(find.descendant(of: find.byType(GlassSheet), matching: find.byType(BackdropFilter)), findsOneWidget);
      expect(find.text('Servers'), findsOneWidget);
      expect(find.text('Manage'), findsOneWidget);
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('every sheet is glass, also a draggable one; dialogs have the light edge (0.75.0, ${b.name})', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
        home: Scaffold(body: Builder(builder: (context) => Column(children: [
          TextButton(
            onPressed: () => showAppSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
                builder: (_) => DraggableScrollableSheet(expand: false, initialChildSize: 0.6, maxChildSize: 0.9,
                    builder: (_, scroll) => ListView(controller: scroll, children: [for (var i = 0; i < 40; i++) Text('line $i')]))),
            child: const Text('sheet'),
          ),
          TextButton(
            onPressed: () => showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('Unpair?'), content: Text('Sure?'))),
            child: const Text('dialog'),
          ),
        ]))),
      ));
      await t.tap(find.text('sheet'));
      await t.pumpAndSettle();
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(find.text('line 0'), findsOneWidget);
      final sheet = t.getRect(find.byType(GlassSheet));
      expect(sheet.height, lessThan(600 * 0.75));   // the glass wraps the draggable sheet, not the whole screen
      Navigator.of(t.element(find.text('line 0'))).pop();
      await t.pumpAndSettle();
      await t.tap(find.text('dialog'));
      await t.pumpAndSettle();
      expect(find.text('Unpair?'), findsOneWidget);
      final theme = Theme.of(t.element(find.text('Unpair?')));
      expect(theme.dialogTheme.shape, isA<RoundedRectangleBorder>());
      expect(t.takeException(), isNull);
    });

    testWidgets('a pushed screen slides in over its own lights and has the glass back arrow (0.75.1, ${b.name})', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => Scaffold(appBar: AppBar(), body: const Text('second screen')))),
          child: const Text('open'),
        ))),
      ));
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));   // half way: both screens carry the lights
      expect(find.text('second screen'), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.byType(GlassBackIcon), findsOneWidget);
      await t.tap(find.byType(GlassBackIcon));
      await t.pumpAndSettle();
      expect(find.text('second screen'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  test('a screen carries the lights only while it moves', () {
    AnimationController at(double v) => AnimationController(vsync: const TestVSync(), value: v);
    final still = at(1), gone = at(0), halfIn = at(0.5);
    expect(GlassPageTransitions.moving(still, gone), isFalse);   // on top and still: the app's own lights show through
    expect(GlassPageTransitions.moving(halfIn, gone), isTrue);   // sliding in
    expect(GlassPageTransitions.moving(still, halfIn), isTrue);  // another screen slides over it
    expect(GlassPageTransitions.moving(still, kAlwaysDismissedAnimation), isFalse);   // what a screen on top really gets
    for (final a in [still, gone, halfIn]) {
      a.dispose();
    }
  });

  test('every platform keeps its own transition, wrapped for the glass look', () {
    final theme = buildTheme(AppColors.dark, Brightness.dark);
    final builders = theme.pageTransitionsTheme.builders;
    expect(builders, isNotEmpty);
    for (final e in const PageTransitionsTheme().builders.entries) {
      final w = builders[e.key];
      expect(w, isA<GlassPageTransitions>());
      expect((w as GlassPageTransitions).inner.runtimeType, e.value.runtimeType);
    }
  });

  for (final b in Brightness.values) {
    testWidgets('the ring and the gauge build in the ${b.name} theme', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
        home: const Scaffold(body: Column(children: [
          Row(children: [MiniRing(92), MiniRing(null)]),
          SegmentGauge(fraction: 0.41, color: Color(0xFF9B6BFF), child: Text('41%')),

        ])),
      ));
      expect(find.text('92'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
      expect(find.text('41%'), findsOneWidget);
      // the liquid glass rim paints without trouble at the bar's size
      await t.pumpWidget(Center(child: SizedBox(width: 300, height: 64,
          child: CustomPaint(foregroundPainter: GlassRimPainter(32, dark: b == Brightness.dark), child: const SizedBox.expand()))));
      expect(t.takeException(), isNull);
    });
  }
}
