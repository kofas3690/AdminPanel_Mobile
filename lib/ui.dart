import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One light palette for the whole app.
class Palette {
  static const bg = Color(0xFFF4F6FA);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE3E8F0);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);
  static const brand = Color(0xFF2563EB);
  static const ok = Color(0xFF16A34A);
  static const warn = Color(0xFFD97706);
  static const bad = Color(0xFFDC2626);
  static const code = Color(0xFFF1F5F9);

  /// A soft background colour for a badge or pill of colour [c].
  static Color tint(Color c) => c.withAlpha(30);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Palette.brand, brightness: Brightness.light)
      .copyWith(primary: Palette.brand, surface: Palette.card, error: Palette.bad);
  OutlineInputBorder field(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.bg, foregroundColor: Palette.ink, elevation: 0, scrolledUnderElevation: 0,
      centerTitle: false, systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(color: Palette.ink, fontSize: 20, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: Palette.card, elevation: 0, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Palette.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46), foregroundColor: Palette.ink, side: const BorderSide(color: Palette.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Palette.card, isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: field(Palette.border), enabledBorder: field(Palette.border), focusedBorder: field(Palette.brand),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Palette.card, selectedColor: Palette.tint(Palette.brand), showCheckmark: false,
      shape: const StadiumBorder(side: BorderSide(color: Palette.border)),
      labelStyle: const TextStyle(color: Palette.ink, fontWeight: FontWeight.w500),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.card, showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    dividerTheme: const DividerThemeData(color: Palette.border, space: 1, thickness: 1),
  );
}

/// A white rounded block with a hairline border: the basic building block of every screen.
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
        child: Text(text, style: const TextStyle(color: Palette.ink, fontSize: 16, fontWeight: FontWeight.w700)),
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
              Text(title, style: const TextStyle(color: Palette.ink, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Palette.muted, fontSize: 12.5)),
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

  static Color colorFor(double p) => p >= 90 ? Palette.bad : p >= 75 ? Palette.warn : Palette.brand;

  @override
  Widget build(BuildContext context) {
    final p = percent;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 84, height: 84,
        child: CustomPaint(
          painter: _RingPainter(p == null ? 0 : (p / 100).clamp(0.0, 1.0), p == null ? Palette.muted : colorFor(p)),
          child: Center(child: Text(p == null ? '-' : '${p.round()}%', style: const TextStyle(color: Palette.ink, fontSize: 18, fontWeight: FontWeight.w700))),
        ),
      ),
      const SizedBox(height: 8),
      Text(label, style: const TextStyle(color: Palette.ink, fontSize: 13, fontWeight: FontWeight.w600)),
      if (caption != null) Text(caption!, style: const TextStyle(color: Palette.muted, fontSize: 11.5)),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  _RingPainter(this.fraction, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    final track = Paint()..style = PaintingStyle.stroke..strokeWidth = 9..color = Palette.border;
    final arc = Paint()..style = PaintingStyle.stroke..strokeWidth = 9..strokeCap = StrokeCap.round..color = color;
    canvas.drawCircle(centre, r, track);
    if (fraction > 0) canvas.drawArc(Rect.fromCircle(center: centre, radius: r), -math.pi / 2, 2 * math.pi * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color;
}

/// A red or amber banner for an error message.
class Notice extends StatelessWidget {
  final String text;
  final Color color;
  const Notice(this.text, {super.key, this.color = Palette.bad});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Palette.tint(color), borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 13.5, height: 1.3))),
        ]),
      );
}

/// A pill for a systemd unit state.
Widget unitPill(String active, String sub) {
  if (active == 'active') return const Pill('Running', Palette.ok);
  if (active == 'failed') return const Pill('Failed', Palette.bad);
  if (active == 'activating' || active == 'deactivating' || active == 'reloading') return Pill(active, Palette.warn);
  return Pill(sub.isEmpty || sub == 'dead' ? 'Stopped' : sub, Palette.muted);
}
