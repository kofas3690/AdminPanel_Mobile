import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'distro.dart';
import 'distro_mark.dart';
import 'ui.dart';

// The home screen pieces of the new look (0.73.0): the big health ring, the three small gauges and the server's logo tile.

/// The big ring at the top of Home: the health score in the middle, a word for how things are under it, and a button that
/// opens the screen explaining the score. [color] and [title] are the same ones the old status banner used.
class HealthHero extends StatelessWidget {
  final int score;
  final String title;
  final Color color;
  final String? note;          // a short line under the ring, such as "A restart is needed"
  final VoidCallback onWhy;
  const HealthHero({super.key, required this.score, required this.title, required this.color, required this.onWhy, this.note});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(children: [
      Semantics(
        label: 'Health score $score. $title',
        child: SizedBox(
          width: 216, height: 216,   // 0.73.2: a little smaller, so Home has room for more
          child: CustomPaint(
            painter: HeroRingPainter(score / 100, dark: dark, track: dark ? const Color(0x14FFFFFF) : const Color(0x1A6D3DF2)),
            child: ExcludeSemantics(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.verified_user_outlined, size: 22, color: dark ? const Color(0xFF4FE3D0) : Glow.teal),
              const SizedBox(height: 4),
              Text('$score', style: TextStyle(color: c.ink, fontSize: 54, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2)),
              const SizedBox(height: 4),
              Text('Health score', style: TextStyle(color: c.muted, fontSize: 13)),
            ])),
          ),
        ),
      ),
      // 0.73.2: the word for how things are sits under the ring; inside it, a long one ran over the ring
      Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: color.withAlpha(36), borderRadius: BorderRadius.circular(99)),
        child: Text(title.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
      ),
      if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note!, textAlign: TextAlign.center, style: TextStyle(color: c.muted, fontSize: 12.5))),
      const SizedBox(height: 10),
      GlowButton(label: 'Why $score? See what lowers it', onTap: onWhy),
    ]);
  }
}

/// The ring itself: a dotted outer circle, a track, and an arc from teal to purple for [fraction] of the way round, with a
/// soft glow in the dark theme.
class HeroRingPainter extends CustomPainter {
  final double fraction;
  final bool dark;
  final Color track;
  HeroRingPainter(this.fraction, {required this.dark, required this.track});

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final outer = size.width / 2 - 3;
    final r = size.width / 2 - 24;
    // the dotted (light) or ticked (dark) outer circle
    const n = 72;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      final dir = Offset(math.cos(a), math.sin(a));
      if (dark) {
        final lit = i / n <= fraction;
        final p = Paint()..strokeWidth = 2.2..strokeCap = StrokeCap.round
          ..color = lit ? Color.lerp(const Color(0xFF4FE3D0), const Color(0xFF9B6BFF), i / n)!.withAlpha(220) : const Color(0x1FFFFFFF);
        canvas.drawLine(centre + dir * (outer - 10), centre + dir * outer, p);
      } else {
        canvas.drawCircle(centre + dir * (outer - 4), 1.3, Paint()..color = const Color(0x99B9A3FF));
      }
    }
    final rect = Rect.fromCircle(center: centre, radius: r);
    canvas.drawCircle(centre, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 11..color = track);
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0) return;
    final shader = const SweepGradient(
      colors: [Glow.teal, Glow.purple, Glow.teal], transform: GradientRotation(-math.pi / 2),
    ).createShader(rect);
    if (dark) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * f, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 14..strokeCap = StrokeCap.round..shader = shader..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    }
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * f, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 11..strokeCap = StrokeCap.round..shader = shader);
  }

  @override
  bool shouldRepaint(HeroRingPainter old) => old.fraction != fraction || old.dark != dark || old.track != track;
}

/// A rounded purple button with a soft glow, for the one main action on a screen.
class GlowButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const GlowButton({super.key, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: const LinearGradient(colors: [Color(0xFF5B2BE0), Color(0xFF8257F5)]),   // 0.73.3: deep enough for white text all along (the pale end was 3:1)
          boxShadow: const [BoxShadow(color: Color(0x599B6BFF), blurRadius: 20, offset: Offset(0, 6))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// The three parts a Home gauge can show, each with its symbol and its colours (0.74.4).
enum GaugePart { cpu, mem, disk }

/// One small gauge on Home, in the dial style of the approved preview (0.74.4): an arc that opens at the bottom with a
/// ring of fine dots that lights up with it, a soft glow in the dark theme, the part's symbol (a chip, a memory stick,
/// a drive) at the top of the dial, the number in a light weight with a small % under it, then the name and a caption
/// such as "3.1 GB" over "of 7.6 GB".
class GaugeTile extends StatelessWidget {
  final double? percent;
  final String label;
  final String caption;
  final GaugePart part;
  final VoidCallback? onTap;
  final String? note; // 0.76.12: one more line in the warning colour ("full in ~12 days")
  const GaugeTile({super.key, required this.percent, required this.label, required this.caption, required this.part, this.onTap, this.note});

  /// The arc's two colours (start, end) for a part: its own pair, a red pair when it is 90% or more, grey when unknown.
  static (Color, Color) colorsFor(GaugePart part, bool dark, double? p) {
    if (p == null) return dark ? (const Color(0xFF71717A), const Color(0xFFA1A1AA)) : (const Color(0xFFA1A1AA), const Color(0xFFD4D4D8));
    if (p >= 90) return dark ? (const Color(0xFFFF5A3C), const Color(0xFFFF8A5C)) : (const Color(0xFFC2331A), const Color(0xFFD9381E));
    return switch (part) {
      GaugePart.cpu => dark ? (const Color(0xFF9B6BFF), const Color(0xFFC3A2FF)) : (const Color(0xFF6D3DF2), const Color(0xFF9B6BFF)),
      GaugePart.mem => dark ? (const Color(0xFF14B8A6), const Color(0xFF4FE3D0)) : (const Color(0xFF0E9F8F), const Color(0xFF14B8A6)),
      GaugePart.disk => dark ? (const Color(0xFFF05A2A), const Color(0xFFFF8A5C)) : (const Color(0xFFD9381E), const Color(0xFFF05A2A)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = percent;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (c1, c2) = colorsFor(part, dark, p);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 12),
          child: Column(children: [
            Semantics(
              label: '$label ${p == null ? 'unknown' : '${p.round()} percent'}',
              child: SizedBox(
                width: 88, height: 88,
                child: CustomPaint(
                  painter: DialArcPainter(p == null ? 0 : (p / 100).clamp(0.0, 1.0), c1, c2,
                      track: dark ? const Color(0x1AFFFFFF) : const Color(0x1F6D3DF2), dotOff: dark ? const Color(0x2EFFFFFF) : const Color(0x475B5B66), glow: dark),
                  child: ExcludeSemantics(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox(width: 19, height: 19, child: CustomPaint(painter: PartIconPainter(part, c1))),
                    Text(p == null ? '-' : '${p.round()}', style: TextStyle(color: c.ink, fontSize: 22, fontWeight: FontWeight.w300, height: 1.1)),
                    Text('%', style: TextStyle(color: c.muted, fontSize: 9.5, height: 1)),
                    const SizedBox(height: 6),
                  ])),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontSize: 13, fontWeight: FontWeight.w700)),
            // 0.73.2: two lines, so "211 MB of 411 MB" is not cut off on a narrow phone
            Text(caption, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 11.5, height: 1.25)),
            if (note != null)
              Text(note!, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.warn, fontSize: 11.5, height: 1.25, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

/// The dial of a Home gauge: from the lower left over the top to the lower right (270 degrees), a thin track, the value
/// as an arc from [c1] to [c2], and 40 fine dots just outside it that take the arc's colour as far as it reaches.
class DialArcPainter extends CustomPainter {
  final double fraction;
  final Color c1, c2, track, dotOff;
  final bool glow;
  DialArcPainter(this.fraction, this.c1, this.c2, {required this.track, required this.dotOff, required this.glow});

  static const start = 3 * math.pi / 4, span = 3 * math.pi / 2;
  static const dots = 40;

  /// How many of the dots are lit for a fraction (the same rule the drawing uses).
  static int litDots(double f) => f <= 0 ? 0 : [for (var i = 0; i < dots; i++) i / (dots - 1)].where((t) => t <= f).length;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2 - 11;
    final rect = Rect.fromCircle(center: centre, radius: r);
    final f = fraction.clamp(0.0, 1.0);
    for (var i = 0; i < dots; i++) {
      final t = i / (dots - 1);
      final a = start + span * t;
      final lit = f > 0 && t <= f;
      canvas.drawCircle(centre + Offset(math.cos(a), math.sin(a)) * (r + 8), lit ? 1.15 : 0.9, Paint()..color = lit ? (t < 0.5 ? c1 : c2) : dotOff);
    }
    canvas.drawArc(rect, start, span, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..color = track);
    if (f <= 0) return;
    final shader = LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: [c1, c2]).createShader(rect);
    if (glow) {
      canvas.drawArc(rect, start, span * f, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 9..strokeCap = StrokeCap.round..shader = shader..color = const Color(0x73FFFFFF)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    }
    canvas.drawArc(rect, start, span * f, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..shader = shader);
  }

  @override
  bool shouldRepaint(DialArcPainter old) =>
      old.fraction != fraction || old.c1 != c1 || old.c2 != c2 || old.track != track || old.dotOff != dotOff || old.glow != glow;
}

/// The symbol of a part, drawn with the same lines as the preview (Material has no memory-stick icon): a chip with pins,
/// a memory stick with its chips and contacts, a drive with its platter. A 24-unit box scaled to the size given.
class PartIconPainter extends CustomPainter {
  final GaugePart part;
  final Color color;
  PartIconPainter(this.part, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = color;
    void line(double x1, double y1, double x2, double y2) => canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p);
    switch (part) {
      case GaugePart.cpu:
        canvas.drawRRect(RRect.fromLTRBR(7, 7, 17, 17, const Radius.circular(1.5)), p);
        for (final x in [9.5, 14.5]) { line(x, 4, x, 7); line(x, 17, x, 20); }
        for (final y in [9.5, 14.5]) { line(4, y, 7, y); line(17, y, 20, y); }
      case GaugePart.mem:
        canvas.drawRRect(RRect.fromLTRBR(3, 7, 21, 16, const Radius.circular(1.5)), p);
        for (final x in [7.0, 11.0, 15.0]) { line(x, 10, x, 13); }
        for (final x in [5.0, 9.0, 15.0, 19.0]) { line(x, 16, x, 18.5); }
      case GaugePart.disk:
        canvas.drawRRect(RRect.fromLTRBR(3.5, 5, 20.5, 19, const Radius.circular(2.5)), p);
        canvas.drawCircle(const Offset(12, 11.5), 3.6, p);
        line(12, 11.5, 14.4, 13.9);
        line(7, 17, 9, 17);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PartIconPainter old) => old.part != part || old.color != color;
}

class _SmallRing extends CustomPainter {
  final double fraction;
  final Color color, track;
  final bool glow;
  _SmallRing(this.fraction, this.color, this.track, this.glow);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.width / 2 - 5;
    final rect = Rect.fromCircle(center: centre, radius: r);
    canvas.drawCircle(centre, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 6..color = track);
    if (fraction <= 0) return;
    if (glow) {   // 0.73.1: a faint glow only; a strong one covered the number when the ring was nearly full
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round..color = color.withAlpha(70)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    }
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round..color = color);
  }

  @override
  bool shouldRepaint(_SmallRing old) => old.fraction != fraction || old.color != color || old.track != track || old.glow != glow;
}

/// The server's own logo on a small glass tile, or a server icon when the panel sends none.
class LogoTile extends StatelessWidget {
  final DistroInfo? info;
  final double size;
  const LogoTile(this.info, {super.key, this.size = 46});
  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    return Container(
      width: size, height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: glassFill(b), borderRadius: BorderRadius.circular(size * 0.32), border: Border.all(color: glassEdge(b))),
      child: (info?.hasLogo ?? false) ? DistroMark(info, size: size * 0.6) : Icon(Icons.dns_rounded, size: size * 0.48, color: context.c.muted),
    );
  }
}

// ---------- 0.74.0: the new look, part 2 ----------

/// A small ring with a health score in it, for the server list. Grey and dashed when there is no score.
class MiniRing extends StatelessWidget {
  final int? score;
  final double size;
  const MiniRing(this.score, {super.key, this.size = 44});

  /// The ring's colour for a score: the same bands as the health score's words (Good, Fair, Poor).
  static Color colorFor(AppColors c, int? s) => s == null ? c.muted : s >= 85 ? c.ok : s >= 60 ? c.warn : c.bad;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = score;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: s == null ? 'No health score' : 'Health $s',
      child: SizedBox(
        width: size, height: size,
        child: CustomPaint(
          painter: _SmallRing(s == null ? 0 : s / 100, colorFor(c, s), dark ? const Color(0x1FFFFFFF) : const Color(0x146D3DF2), dark),
          child: Center(child: Text(s == null ? '-' : '$s', style: TextStyle(color: s == null ? c.muted : c.ink, fontSize: 12.5, fontWeight: FontWeight.w700))),
        ),
      ),
    );
  }
}

/// The big gauge of the Performance screen: [segments] blocks on an arc of 240 degrees, lit up to [fraction], purple
/// (amber or red past the panel's own alert levels), with a soft glow in the dark theme. [child] sits in the middle.
class SegmentGauge extends StatelessWidget {
  final double? fraction;
  final Color color;
  final Widget child;
  final double size;
  const SegmentGauge({super.key, required this.fraction, required this.color, required this.child, this.size = 240});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size, height: size * 0.84,
      child: CustomPaint(
        painter: SegmentGaugePainter(fraction ?? 0, color, dark ? const Color(0x1AFFFFFF) : const Color(0x1A6D3DF2), dark),
        child: Padding(padding: EdgeInsets.only(top: size * 0.16), child: Center(child: child)),
      ),
    );
  }
}

class SegmentGaugePainter extends CustomPainter {
  final double fraction;
  final Color color, track;
  final bool glow;
  static const segments = 18;
  SegmentGaugePainter(this.fraction, this.color, this.track, this.glow);

  /// How many blocks are lit for a fraction: none at 0, all at 1, and at least one for anything above 0.
  static int lit(double f) => f <= 0 ? 0 : math.max(1, (f.clamp(0.0, 1.0) * segments).round());

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.width / 2);
    final outer = size.width / 2 - 6, inner = outer - size.width * 0.12;
    const start = math.pi * 5 / 6, sweep = math.pi * 4 / 3;   // from the lower left, over the top, to the lower right
    const gap = 0.045;
    final n = lit(fraction);
    final light = Color.lerp(color, Colors.white, 0.45)!;
    for (var i = 0; i < segments; i++) {
      final a0 = start + sweep * i / segments + gap / 2, a1 = start + sweep * (i + 1) / segments - gap / 2;
      final path = Path()
        ..arcTo(Rect.fromCircle(center: centre, radius: outer), a0, a1 - a0, true)
        ..arcTo(Rect.fromCircle(center: centre, radius: inner), a1, a0 - a1, false)
        ..close();
      final on = i < n;
      final col = on ? Color.lerp(color, light, i / segments)! : track;
      if (on && glow) canvas.drawPath(path, Paint()..color = col.withAlpha(90)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawPath(path, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(SegmentGaugePainter old) => old.fraction != fraction || old.color != color || old.track != track || old.glow != glow;
}


/// Home's top part, laid out for the room there is (0.75.9). With 760 dp or more (a tablet, or a phone turned sideways:
/// pages are at most 840 dp wide, so Home has about 808) the health ring sits on the left and the dials and tiles beside it,
/// so the top shows without scrolling and the tiles have room for their words. From 600 dp the ring is on top and the dials
/// beside the tiles; below that, one column. The width is the room this widget is given, not the screen's.
class HomeTop extends StatelessWidget {
  final Widget hero, dials;
  final List<Widget> side;          // the maintenance card and the tile rows, beside or under the dials
  const HomeTop({super.key, required this.hero, required this.dials, required this.side});

  static const sideBySide = 760.0, twoColumns = 600.0, heroWidth = 300.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        if (w >= sideBySide) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              SizedBox(width: heroWidth, child: hero),
              const SizedBox(width: 16),
              Expanded(child: Column(mainAxisSize: MainAxisSize.min, children: [dials, const SizedBox(height: 12), ...side])),
            ]),
          );
        }
        if (w >= twoColumns) {
          return Column(children: [
            hero,
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 5, child: dials),
                const SizedBox(width: 12),
                Expanded(flex: 6, child: Column(children: side)),
              ]),
            ),
          ]);
        }
        return Column(children: [hero, const SizedBox(height: 12), dials, const SizedBox(height: 12), ...side]);
      });
}
