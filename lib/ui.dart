import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Every colour the app uses, for one theme. Read it with `context.c` so a theme change repaints everything.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color bg, card, border, ink, muted, brand, ok, warn, bad, code;
  const AppColors({
    required this.bg, required this.card, required this.border, required this.ink, required this.muted,
    required this.brand, required this.ok, required this.warn, required this.bad, required this.code,
  });

  static const light = AppColors(
    bg: Color(0xFFF4F6FA), card: Color(0xFFFFFFFF), border: Color(0xFFE3E8F0), ink: Color(0xFF0F172A), muted: Color(0xFF64748B),
    brand: Color(0xFF2563EB), ok: Color(0xFF16A34A), warn: Color(0xFFD97706), bad: Color(0xFFDC2626), code: Color(0xFFF1F5F9),
  );

  static const dark = AppColors(
    bg: Color(0xFF191919), card: Color(0xFF262626), border: Color(0xFF343434), ink: Color(0xFFEDEDED), muted: Color(0xFF9A9A9A),
    brand: Color(0xFF60A5FA), ok: Color(0xFF4ADE80), warn: Color(0xFFFBBF24), bad: Color(0xFFF87171), code: Color(0xFF141414),
  );

  /// The dark theme's page is a soft vertical gradient from this colour (top) to [dark].bg (bottom).
  static const darkTop = Color(0xFF202020);

  @override
  AppColors copyWith({Color? bg, Color? card, Color? border, Color? ink, Color? muted, Color? brand, Color? ok, Color? warn, Color? bad, Color? code}) =>
      AppColors(
        bg: bg ?? this.bg, card: card ?? this.card, border: border ?? this.border, ink: ink ?? this.ink, muted: muted ?? this.muted,
        brand: brand ?? this.brand, ok: ok ?? this.ok, warn: warn ?? this.warn, bad: bad ?? this.bad, code: code ?? this.code,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bg: l(bg, other.bg), card: l(card, other.card), border: l(border, other.border), ink: l(ink, other.ink), muted: l(muted, other.muted),
      brand: l(brand, other.brand), ok: l(ok, other.ok), warn: l(warn, other.warn), bad: l(bad, other.bad), code: l(code, other.code),
    );
  }
}

extension AppColorsContext on BuildContext {
  /// The colours of the current theme.
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}

class Palette {
  /// A soft background colour for a badge or pill of colour [c].
  static Color tint(Color c) => c.withAlpha(34);
}

/// The widest a page is allowed to be, in logical pixels. On a tablet (or a phone turned sideways) lists and cards would
/// otherwise stretch across the whole screen; beyond this width the app stays this wide and centred. A phone is narrower,
/// so nothing changes there.
const double kMaxPageWidth = 840;

/// Centres [page] and keeps it at most [kMaxPageWidth] wide. Narrower screens get the page unchanged.
Widget limitWidth(Widget page) => LayoutBuilder(builder: (context, box) {
      if (!box.hasBoundedWidth || !box.hasBoundedHeight || box.maxWidth <= kMaxPageWidth) return page;
      return Center(child: SizedBox(width: kMaxPageWidth, height: box.maxHeight, child: page));
    });

/// Puts the dark theme's gradient behind every page (the pages themselves are transparent in the dark theme), and keeps every page within [kMaxPageWidth].
/// Closes the on-screen keyboard (0.37.1). Every text field calls it on a tap anywhere outside it (another text field counts
/// as inside, so moving between fields keeps the keyboard), and Enter on the last field of a form closes it too.
void hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

Widget appBackground(BuildContext context, Widget? child) {
  final page = limitWidth(child ?? const SizedBox.shrink());
  if (Theme.of(context).brightness != Brightness.dark) return ColoredBox(color: context.c.bg, child: page);
  return DecoratedBox(
    decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [AppColors.darkTop, Color(0xFF191919)])),
    child: page,
  );
}

ThemeData buildTheme(AppColors c, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: c.brand, brightness: brightness)
      .copyWith(primary: c.brand, surface: c.card, onSurface: c.ink, error: c.bad);
  OutlineInputBorder field(Color col) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: col));
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: brightness == Brightness.dark ? Colors.transparent : c.bg, // dark: the gradient behind every page (see appBackground)
    extensions: <ThemeExtension<dynamic>>[c],
    appBarTheme: AppBarTheme(
      backgroundColor: brightness == Brightness.dark ? Colors.transparent : c.bg, foregroundColor: c.ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      systemOverlayStyle: brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: c.card, elevation: 0, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46), foregroundColor: c.ink, side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: c.card, isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: field(c.border), enabledBorder: field(c.border), focusedBorder: field(c.brand),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.card, selectedColor: Palette.tint(c.brand), showCheckmark: false,
      shape: StadiumBorder(side: BorderSide(color: c.border)),
      labelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w500),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.card, showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    dividerTheme: DividerThemeData(color: c.border, space: 1, thickness: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.card, surfaceTintColor: Colors.transparent, elevation: 0, height: 66, indicatorColor: Palette.tint(c.brand),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: s.contains(WidgetState.selected) ? c.brand : c.muted)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? c.brand : c.muted)),
    ),
  );
}

/// A rounded block with a hairline border: the basic building block of every screen.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: padding, child: child));
}

/// A small rounded label such as "Running" or "Failed".
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Palette.tint(color), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

/// An icon on a soft coloured rounded square.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge(this.icon, this.color, {super.key, this.size = 42});
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        decoration: BoxDecoration(color: Palette.tint(color), borderRadius: BorderRadius.circular(size * 0.3)),
        child: Icon(icon, color: color, size: size * 0.52),
      );
}

/// A section heading above a group of blocks.
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(text, style: TextStyle(color: context.c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

/// A large tappable tile with an icon, for the home screen.
class ActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, subtitle;
  final VoidCallback onTap;
  const ActionTile({super.key, required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap});
  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(icon, color),
              const SizedBox(height: 14),
              Text(title, style: TextStyle(color: context.c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12.5)),
            ]),
          ),
        ),
      );
}

/// The gauge from the approved dial design: a thin gradient arc that opens at the bottom (270 degrees, cyan to green to
/// yellow, turning to orange and pink when busy), a ring of fine dots around it, a soft glow in the dark theme, a small icon,
/// the number in a light weight with a small % under it, and the name and amount beside it.
class Dial extends StatelessWidget {
  final double? percent;
  final String label, value;
  final String? unit, caption;
  final IconData icon;
  final double size;
  const Dial({super.key, required this.percent, required this.label, required this.value, this.unit, this.caption, required this.icon, this.size = 92});

  static const cool = [Color(0xFF22D3EE), Color(0xFF34D399), Color(0xFFFACC15)];
  static const warm = [Color(0xFF22D3EE), Color(0xFF4ADE80), Color(0xFFFACC15), Color(0xFFFB923C), Color(0xFFF472B6)];

  /// The arc colours for a reading: calm until it is busy (75 and over), then the warm set.
  static List<Color> colorsFor(double p) => p >= 75 ? warm : cool;

  /// A word for how busy the processor is, for the text beside the dial.
  static String busyWord(double? p) => p == null ? '-' : p < 25 ? 'Low' : p < 75 ? 'Normal' : p < 90 ? 'High' : 'Very high';

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = percent;
    final f = p == null ? 0.0 : (p / 100).clamp(0.0, 1.0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(children: [
      SizedBox(
        width: size, height: size,
        child: CustomPaint(
          painter: _DialPainter(f, p == null ? [c.muted, c.muted] : colorsFor(p), c.border, c.muted, dark),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 14, color: c.muted),
            Text(p == null ? '-' : '${p.round()}', style: TextStyle(color: c.ink, fontSize: 27, fontWeight: FontWeight.w300, height: 1.05)),
            Text('%', style: TextStyle(color: c.muted, fontSize: 11, height: 1)),
          ]),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: c.muted, fontSize: 14)),
        const SizedBox(height: 2),
        Text.rich(TextSpan(children: [
          TextSpan(text: value, style: TextStyle(color: c.ink, fontSize: 28, fontWeight: FontWeight.w300)),
          if (unit != null) TextSpan(text: ' $unit', style: TextStyle(color: c.ink, fontSize: 14, fontWeight: FontWeight.w500)),
        ])),
        if (caption != null) Text(caption!, style: TextStyle(color: c.muted, fontSize: 12)),
      ])),
    ]);
  }
}

class _DialPainter extends CustomPainter {
  final double fraction;
  final List<Color> colors;
  final Color track, dot;
  final bool glow;
  _DialPainter(this.fraction, this.colors, this.track, this.dot, this.glow);

  static const _start = 3 * math.pi / 4; // bottom left; the arc runs clockwise over the top to the bottom right
  static const _span = 3 * math.pi / 2;

  Color _at(double t) {
    final x = t.clamp(0.0, 1.0) * (colors.length - 1);
    final i = x.floor().clamp(0, colors.length - 2);
    return Color.lerp(colors[i], colors[i + 1], x - i)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2 - 11;
    final rect = Rect.fromCircle(center: centre, radius: r);
    // fine dots outside the arc; the ones the arc has reached take its colour
    const n = 46;
    for (var i = 0; i < n; i++) {
      final t = i / (n - 1);
      final a = _start + _span * t;
      final lit = fraction > 0 && t <= fraction;
      final paint = Paint()..color = lit ? _at(t).withAlpha(200) : dot.withAlpha(70);
      canvas.drawCircle(centre + Offset(math.cos(a), math.sin(a)) * (r + 8.5), lit ? 1.1 : 0.9, paint);
    }
    final trackPaint = Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..color = track.withAlpha(120);
    canvas.drawArc(rect, _start, _span, false, trackPaint);
    if (fraction <= 0) return;
    Shader shader(int alpha) => SweepGradient(
          startAngle: 0, endAngle: _span, colors: [for (final c in colors) c.withAlpha(alpha)], transform: const GradientRotation(_start),
        ).createShader(rect);
    final sweep = _span * fraction;
    if (glow) {
      final g = Paint()..style = PaintingStyle.stroke..strokeWidth = 11..strokeCap = StrokeCap.round..shader = shader(90)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawArc(rect, _start, sweep, false, g);
    }
    final arc = Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..shader = shader(255);
    canvas.drawArc(rect, _start, sweep, false, arc);
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.fraction != fraction || old.colors != colors || old.track != track || old.dot != dot || old.glow != glow;
}

/// A circular gauge: the percentage in the middle, a label and an optional caption under it.
class Ring extends StatelessWidget {
  final double? percent;
  final String label;
  final String? caption;
  const Ring({super.key, required this.percent, required this.label, this.caption});

  static Color colorFor(AppColors c, double p) => p >= 90 ? c.bad : p >= 75 ? c.warn : c.brand;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = percent;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 84, height: 84,
        child: CustomPaint(
          painter: _RingPainter(p == null ? 0 : (p / 100).clamp(0.0, 1.0), p == null ? c.muted : colorFor(c, p), c.border),
          child: Center(child: Text(p == null ? '-' : '${p.round()}%', style: TextStyle(color: c.ink, fontSize: 18, fontWeight: FontWeight.w700))),
        ),
      ),
      const SizedBox(height: 8),
      Text(label, style: TextStyle(color: c.ink, fontSize: 13, fontWeight: FontWeight.w600)),
      if (caption != null) Text(caption!, style: TextStyle(color: c.muted, fontSize: 11.5)),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color, track;
  _RingPainter(this.fraction, this.color, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    final trackPaint = Paint()..style = PaintingStyle.stroke..strokeWidth = 9..color = track;
    final arc = Paint()..style = PaintingStyle.stroke..strokeWidth = 9..strokeCap = StrokeCap.round..color = color;
    canvas.drawCircle(centre, r, trackPaint);
    if (fraction > 0) canvas.drawArc(Rect.fromCircle(center: centre, radius: r), -math.pi / 2, 2 * math.pi * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color || old.track != track;
}

/// A banner for an error or a note. Pass a colour from `context.c` (the default is red).
class Notice extends StatelessWidget {
  final String text;
  final Color? color;
  const Notice(this.text, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final col = color ?? context.c.bad;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Palette.tint(col), borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, color: col, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: col, fontSize: 13.5, height: 1.3))),
      ]),
    );
  }
}

/// A pill for a systemd unit state.
Widget unitPill(BuildContext context, String active, String sub) {
  final c = context.c;
  if (active == 'active') return Pill('Running', c.ok);
  if (active == 'failed') return Pill('Failed', c.bad);
  if (active == 'activating' || active == 'deactivating' || active == 'reloading') return Pill(active, c.warn);
  return Pill(sub.isEmpty || sub == 'dead' ? 'Stopped' : sub, c.muted);
}

/// The wide status bar at the top of Overview: solid colour, white text. Tap for details when [onTap] is set.
class StatusBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, subtitle;
  final VoidCallback? onTap;
  const StatusBanner({super.key, required this.icon, required this.color, required this.title, required this.subtitle, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: color, borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16), onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: Colors.white)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800)),
                Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ])),
              if (onTap != null) const Icon(Icons.chevron_right_rounded, color: Colors.white70),
            ]),
          ),
        ),
      );
}

/// A small summary tile: an icon, a number or short word, and a caption. Tap to open the screen it summarises.
class StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value, caption;
  final VoidCallback? onTap;
  const StatTile({super.key, required this.icon, required this.color, required this.value, required this.caption, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Panel(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            IconBadge(icon, color, size: 36),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.ink, fontSize: 15, fontWeight: FontWeight.w800)),
              Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12)),
            ])),
          ]),
        ),
      );
}

/// The top of a tab screen (Services, Alerts, Backups) in the approved mockups: the server chip and the alert bell on one
/// row, then a large title with an optional subtitle and small actions. Pass the same [topBar] the Home tab uses.
/// Leaves room for the status bar itself, because the tab screens sit directly under the system bar.
class TabHeader extends StatelessWidget {
  final Widget topBar;
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const TabHeader({super.key, required this.topBar, required this.title, this.subtitle, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8 + MediaQuery.of(context).padding.top, 16, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        topBar,
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.only(left: 4), child: Text(title, style: TextStyle(color: c.ink, fontSize: 28, fontWeight: FontWeight.w800)))),
          ...actions,
        ]),
        if (subtitle != null) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 0), child: Text(subtitle!, style: TextStyle(color: c.muted, fontSize: 13.5))),
      ]),
    );
  }
}

/// An app bar that only holds the back arrow (the screen's name is the large [PageHeading] below it), as in the mockups.
AppBar plainBar() => AppBar(scrolledUnderElevation: 0);

/// A large screen title with an optional one-line subtitle, the first thing in a pushed screen's list.
class PageHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  const PageHeading(this.title, {super.key, this.subtitle});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: c.ink, fontSize: 28, fontWeight: FontWeight.w800)),
        if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, style: TextStyle(color: c.muted, fontSize: 13.5)),
      ]),
    );
  }
}
