import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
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
    bg: Color(0xFFF5F4F8), card: Color(0xFFFFFFFF), border: Color(0xFFE6E3EE), ink: Color(0xFF18181B), muted: Color(0xFF5B5B66),
    brand: Color(0xFF6D3DF2), ok: Color(0xFF0B6F55), warn: Color(0xFFA14A07), bad: Color(0xFFC2331A), code: Color(0xFFF1EFF6),   // 0.73.3: green, amber and red a shade darker, to read at 4.5:1 on the glass
  );

  static const dark = AppColors(
    bg: Color(0xFF0E0E10), card: Color(0xFF1C1C20), border: Color(0xFF2C2C33), ink: Color(0xFFEDEDEF), muted: Color(0xFFA1A1AA),
    brand: Color(0xFF9B6BFF), ok: Color(0xFF4ADE9F), warn: Color(0xFFFF8A3D), bad: Color(0xFFFF5A3C), code: Color(0xFF141416),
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

/// The three glow colours of the new look (0.73.0): purple (the brand), teal and ember. They tint the soft lights behind
/// every page and colour the home screen gauges.
class Glow {
  static const purple = Color(0xFF7C4DFF);
  static const teal = Color(0xFF14B8A6);
  static const ember = Color(0xFFF05A2A);
  static const lilac = Color(0xFFB9A3FF), mint = Color(0xFF8FE8DA), peach = Color(0xFFFFB199);  // the light theme's softer lights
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

/// Closes the on-screen keyboard (0.37.1). Every text field calls it on a tap anywhere outside it (another text field counts
/// as inside, so moving between fields keeps the keyboard), and Enter on the last field of a form closes it too.
void hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

/// Puts the page colour and three soft coloured lights behind every page (pages themselves are see-through), and keeps every
/// page within [kMaxPageWidth]. The lights are plain radial gradients, drawn once, so they cost nothing while scrolling; the
/// see-through cards over them give the glass look (0.73.0).
Widget appBackground(BuildContext context, Widget? child) {
  final page = limitWidth(child ?? const SizedBox.shrink());
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Stack(fit: StackFit.expand, children: [
    RepaintBoundary(child: _Lights(dark: dark, base: context.c.bg)),
    page,
  ]);
}

class _Lights extends StatelessWidget {
  final bool dark;
  final Color base;
  const _Lights({required this.dark, required this.base});

  Widget _light(Alignment at, Color col, int alpha) => Align(
        alignment: at,
        child: FractionallySizedBox(
          widthFactor: 1.3, heightFactor: 0.6,
          child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(colors: [col.withAlpha(alpha), col.withAlpha(0)]))),
        ),
      );

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: base,
        child: Stack(fit: StackFit.expand, children: dark
            ? [_light(const Alignment(-1.2, -0.75), Glow.purple, 80), _light(const Alignment(1.3, 0.1), Glow.teal, 46), _light(const Alignment(1.1, 1.15), Glow.ember, 62)]
            : [_light(const Alignment(-1.2, -0.8), Glow.lilac, 120), _light(const Alignment(1.3, 0.1), Glow.mint, 100), _light(const Alignment(1.1, 1.15), Glow.peach, 110)]),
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
    scaffoldBackgroundColor: Colors.transparent, // the colour and lights behind every page (see appBackground)
    extensions: <ThemeExtension<dynamic>>[c],
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent, foregroundColor: c.ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      systemOverlayStyle: brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w700),
    ),
    // glass: see-through cards with a light edge over the page lights (0.73.0)
    cardTheme: CardThemeData(
      color: glassFill(brightness), elevation: 0, margin: EdgeInsets.zero, surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: glassEdge(brightness))),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46), foregroundColor: c.ink, side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: glassFill(brightness), isDense: true,   // 0.75.0: glass
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: field(c.border), enabledBorder: field(c.border), focusedBorder: field(c.brand),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: glassFill(brightness), selectedColor: Palette.tint(c.brand), showCheckmark: false,   // 0.75.0: glass
      shape: StadiumBorder(side: BorderSide(color: glassEdge(brightness))),
      labelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w500),
    ),
    // 0.75.0: dialogs are nearly solid glass with the light edge (their words must read over anything)
    dialogTheme: DialogThemeData(
      backgroundColor: brightness == Brightness.dark ? const Color(0xF21C1C22) : const Color(0xF7FFFFFF), surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: BorderSide(color: glassEdge(brightness))),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.card, showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    // 0.75.1: pushed screens in glass. While a screen slides in or out, it carries the lights itself, so the screen under it
    // never shows through (pages are see-through); once still, the lights behind the whole app show again.
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      for (final e in const PageTransitionsTheme().builders.entries) e.key: GlassPageTransitions(e.value),
    }),
    // 0.75.1: the back arrow sits in a small glass circle, as on iOS
    actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (context) => GlassBackIcon(dark: brightness == Brightness.dark)),
    // 0.75.1: segmented buttons and pop-up menus in glass
    segmentedButtonTheme: SegmentedButtonThemeData(style: ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Palette.tint(c.brand) : glassFill(brightness)),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.brand : c.ink),
      side: WidgetStatePropertyAll(BorderSide(color: glassEdge(brightness))),
    )),
    popupMenuTheme: PopupMenuThemeData(
      color: brightness == Brightness.dark ? const Color(0xF21C1C22) : const Color(0xF7FFFFFF), surfaceTintColor: Colors.transparent, elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: glassEdge(brightness))),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    dividerTheme: DividerThemeData(color: c.border, space: 1, thickness: 1),
    // the bar is a dark glass pill in both themes (see FloatingNavBar), so its colours do not follow the theme
    // 0.74.1: the bar is clear liquid glass (see FloatingNavBar), so its words follow the theme: light on dark pages, dark on
    // light ones, each with a soft halo so they stay readable over whatever scrolls under the bar
    navigationBarTheme: _navTheme(brightness == Brightness.dark),
  );
}

/// Room to leave at the end of a tab's list (0.73.1): the pages of the main tabs run on under the floating bottom bar,
/// so their last item can scroll up above it. It is the bar's height there, and the phone's own bottom edge elsewhere.
double navRoom(BuildContext context) => MediaQuery.paddingOf(context).bottom;

NavigationBarThemeData _navTheme(bool dark) {
  final on = dark ? Colors.white : const Color(0xFF18181B);
  final off = dark ? const Color(0xE6FFFFFF) : const Color(0xFF3F3F46);
  final halo = [Shadow(color: dark ? const Color(0x99000000) : const Color(0xCCFFFFFF), blurRadius: 6)];
  return NavigationBarThemeData(
    backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent, shadowColor: Colors.transparent, elevation: 0, height: 64,
    // the chosen tab is a small glass bubble of its own, as on iOS
    indicatorColor: dark ? const Color(0x2EFFFFFF) : const Color(0x80FFFFFF),
    indicatorShape: StadiumBorder(side: BorderSide(color: dark ? const Color(0x47FFFFFF) : const Color(0xE6FFFFFF))),
    labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11, shadows: halo,
        fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: s.contains(WidgetState.selected) ? on : off)),
    iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 22, shadows: halo, color: s.contains(WidgetState.selected) ? on : off)),
  );
}

/// Page transitions for the glass look (0.75.1). Pages are see-through over the lights behind the whole app, so while one
/// screen slides over another both would show at once. This wraps the platform's own transition (so the motion and the
/// back gesture stay as they were) and, only while the screen moves, paints the lights behind it.
class GlassPageTransitions extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const GlassPageTransitions(this.inner);

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => inner.delegatedTransition;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final backed = AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, page) => moving(animation, secondaryAnimation)
          ? Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: _Lights(dark: Theme.of(context).brightness == Brightness.dark, base: context.c.bg)),
              page!,
            ])
          : page!,
    );
    return inner.buildTransitions<T>(route, context, animation, secondaryAnimation, backed);
  }

  /// True while the screen slides in or out, or while another screen slides over it.
  static bool moving(Animation<double> animation, Animation<double> secondary) =>
      animation.status != AnimationStatus.completed || secondary.status != AnimationStatus.dismissed;
}

/// The back arrow in a small glass circle (0.75.1).
class GlassBackIcon extends StatelessWidget {
  final bool dark;
  const GlassBackIcon({super.key, required this.dark});
  @override
  Widget build(BuildContext context) => Container(
        width: 36, height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? const Color(0x1FFFFFFF) : const Color(0x99FFFFFF),
          border: Border.all(color: glassEdge(dark ? Brightness.dark : Brightness.light)),
        ),
        child: Icon(Icons.arrow_back_rounded, size: 20, color: context.c.ink),
      );
}

/// A glass box inside a card or sheet (0.75.1): for command output, notes and the like, in place of a solid grey box.
BoxDecoration glassBox(BuildContext context, {double radius = 12}) {
  final b = Theme.of(context).brightness;
  return BoxDecoration(color: glassFill(b), borderRadius: BorderRadius.circular(radius), border: Border.all(color: glassEdge(b)));
}

/// The bright rim of liquid glass (0.74.1): a thin line round the shape that catches the light at the top left and the
/// bottom right and fades between them, as on iOS. Drawn over the glass, never over the page.
class GlassRimPainter extends CustomPainter {
  final double radius;
  final bool dark;
  GlassRimPainter(this.radius, {required this.dark});
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(0.6);
    final shine = LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: dark
          ? const [Color(0xCCFFFFFF), Color(0x24FFFFFF), Color(0x14FFFFFF), Color(0x8CFFFFFF)]
          : const [Color(0xFFFFFFFF), Color(0x99FFFFFF), Color(0x66FFFFFF), Color(0xE6FFFFFF)],
      stops: const [0, 0.35, 0.65, 1],
    ).createShader(Offset.zero & size);
    canvas.drawRRect(r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..shader = shine);
    // a faint second line just inside the top edge: the glass's thickness
    final inner = r.deflate(1.6);
    final top = const LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [Color(0x40FFFFFF), Color(0x00FFFFFF)])
        .createShader(Offset.zero & size);
    canvas.drawRRect(inner, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..shader = top);
  }
  @override
  bool shouldRepaint(GlassRimPainter old) => old.radius != radius || old.dark != dark;
}

/// A bottom sheet in the new look (0.74.5): frosted glass over the page, with the page's soft coloured lights and the
/// bright rim of liquid glass, and its own drag handle. Open it with [glassSheetStyle] (a clear sheet, so this shows).
class GlassSheet extends StatelessWidget {
  final Widget child;
  const GlassSheet({super.key, required this.child});
  static const double radius = 28;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = context.c;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(radius)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: CustomPaint(
          foregroundPainter: GlassRimPainter(radius, dark: dark),
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark
                ? const [Color(0xCC1C1C22), Color(0xEB121216)]
                : const [Color(0xD9FFFFFF), Color(0xF0F5F4F8)])),
            child: Stack(children: [
              Positioned.fill(child: IgnorePointer(child: Opacity(opacity: 0.8, child: _Lights(dark: dark, base: Colors.transparent)))),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 8),
                  child: Container(width: 38, height: 5, decoration: BoxDecoration(color: c.muted.withAlpha(110), borderRadius: BorderRadius.circular(3))),
                ),
                Flexible(child: child),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Opens [builder]'s content in a [GlassSheet].
Future<T?> showGlassSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(GlassSheet.radius))),
      builder: (context) => GlassSheet(child: builder(context)),
    );

/// Every bottom sheet of the app opens through this (0.75.0), so all of them are glass: the same options the app's sheets
/// used with showModalBottomSheet. [showDragHandle] is kept for the callers; the glass sheet always draws its own handle.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = true,
  bool useSafeArea = false,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(GlassSheet.radius))),
      builder: (context) => GlassSheet(child: builder(context)),
    );

/// A rounded glass button with a light edge (0.74.5), for the actions at the foot of a glass sheet.
ButtonStyle glassButton(BuildContext context) {
  final b = Theme.of(context).brightness;
  return OutlinedButton.styleFrom(
    backgroundColor: glassFill(b), foregroundColor: context.c.ink, minimumSize: const Size(0, 48),
    side: BorderSide(color: glassEdge(b)), shape: const StadiumBorder(),
  );
}

/// Fades the top and bottom [edge] pixels of a scrolling list (0.74.5), so items slide softly under a sheet's
/// header and buttons instead of being cut off by a hard line.
Widget fadeEdges(Widget list, {double edge = 16}) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) {
        final t = r.height <= 0 ? 0.0 : (edge / r.height).clamp(0.0, 0.4);
        return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, t, 1 - t, 1]).createShader(r);
      },
      child: list,
    );

/// The see-through fill of a glass card.
Color glassFill(Brightness b) => b == Brightness.dark ? const Color(0x0DFFFFFF) : const Color(0x85FFFFFF);   // 0.74.1: clearer

/// The light edge of a glass card.
Color glassEdge(Brightness b) => b == Brightness.dark ? const Color(0x1CFFFFFF) : const Color(0xD9FFFFFF);

/// Colours 1.5 times as strong, the "vibrancy" of liquid glass (a standard saturation matrix).
const List<double> _saturate = [
  1.3936, -0.3576, -0.036, 0, 0,
  -0.1064, 1.1424, -0.036, 0, 0,
  -0.1064, -0.3576, 1.464, 0, 0,
  0, 0, 0, 1, 0,
];

/// Room between the bottom bar's round ends and its first and last tabs (0.74.2).
const double navInset = 10;

/// The bottom bar of the new look (0.73.0): [bar] (a NavigationBar) inside a dark frosted pill that floats above the bottom
/// of the screen. The blur is the only one in the app, so it stays cheap on slower phones.
class FloatingNavBar extends StatelessWidget {
  final Widget bar;
  const FloatingNavBar({super.key, required this.bar});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(32);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: radius, boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 22, offset: Offset(0, 8))]),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              // 0.74.1, liquid glass: only a light blur with stronger colour, so the page under the bar stays visible
              filter: ImageFilter.compose(outer: ImageFilter.blur(sigmaX: 5, sigmaY: 5), inner: const ColorFilter.matrix(_saturate)),
              child: CustomPaint(
                foregroundPainter: GlassRimPainter(32, dark: dark),
                child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark
                      ? const [Color(0x24FFFFFF), Color(0x0AFFFFFF)]
                      : const [Color(0x6BFFFFFF), Color(0x38FFFFFF)]),
                  borderRadius: radius,
                ),
                // 0.74.2: room inside the pill's round ends, so the chosen tab's bubble (on Home or More) is not cut off by the curve
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: navInset),
                  child: MediaQuery.removePadding(context: context, removeBottom: true, child: bar),
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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

/// Cards two by two when there is room (0.76.0): with [minWidth] or more (a tablet, or a phone turned sideways: pages are at
/// most 840 dp wide), each row holds two of [children], top-aligned, with [gap] between; an odd last one keeps half the
/// width, so cards never change size from row to row. Narrower, or with fewer than two, they stay one column, as on a
/// phone. The children keep their own spacing below them.
class TwoUp extends StatelessWidget {
  final List<Widget> children;
  final double gap, minWidth;
  const TwoUp({super.key, required this.children, this.gap = 12, this.minWidth = TwoUp.wideFrom});
  static const wideFrom = 760.0;

  /// The rows a list of [n] items takes at [width]: n on a phone, half (rounded up) when two fit side by side.
  static int rows(int n, double width) => width >= wideFrom && n > 1 ? (n + 1) ~/ 2 : n;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < minWidth || children.length < 2) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i += 2)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: children[i]),
              SizedBox(width: gap),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
            ]),
        ]);
      });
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
              // 0.75.9: two lines before cutting a word ("Last backup succeeded", "Install, schedule restart")
              Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.ink, fontSize: 15, fontWeight: FontWeight.w800, height: 1.2)),
              Text(caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12)),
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
