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
    bg: Color(0xFF0B1220), card: Color(0xFF131C2E), border: Color(0xFF24324B), ink: Color(0xFFE6EDF7), muted: Color(0xFF93A3BA),
    brand: Color(0xFF60A5FA), ok: Color(0xFF4ADE80), warn: Color(0xFFFBBF24), bad: Color(0xFFF87171), code: Color(0xFF0E1626),
  );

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

ThemeData buildTheme(AppColors c, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: c.brand, brightness: brightness)
      .copyWith(primary: c.brand, surface: c.card, onSurface: c.ink, error: c.bad);
  OutlineInputBorder field(Color col) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: col));
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    extensions: <ThemeExtension<dynamic>>[c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg, foregroundColor: c.ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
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
