import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'distro.dart';

/// The logo at [size], or nothing at all when there is none or it cannot be drawn (so a bad image never breaks a screen).
class DistroMark extends StatelessWidget {
  final DistroInfo? info;
  final double size;
  const DistroMark(this.info, {super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final i = info;
    if (i == null || !i.hasLogo) return const SizedBox.shrink();
    const none = SizedBox.shrink();
    final Widget img = i.svg != null
        ? SvgPicture.string(i.svg!, width: size, height: size, fit: BoxFit.contain, errorBuilder: (_, __, ___) => none)
        : Image.memory(i.png!, width: size, height: size, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, __, ___) => none);
    return SizedBox(width: size, height: size, child: img);
  }
}
