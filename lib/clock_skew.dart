import 'package:material_ui/material_ui.dart';
import 'clock.dart' show clockFar;
import 'ui.dart';

/// The server's clock against the phone's (app 0.75.2, panel 7.9.74): Home compares the server's `time` in the summary
/// with the middle of when the phone asked and when the answer came. Past 2 minutes it shows a warning with Fix the clock,
/// which sets the server's clock to the phone's, as the web panel's banner does with the browser's (7.9.70). A clock hours
/// off breaks package updates ("Release file is not valid yet"), sign-in codes and certificates.

/// Seconds the server's clock is behind the phone's (negative: ahead), or null when it cannot be told: no time in the
/// answer, or the answer took over 10 seconds.
double? clockSkew(int sentMs, int gotMs, double? serverSeconds) {
  if (serverSeconds == null || gotMs < sentMs || gotMs - sentMs > 10000) return null;
  return (sentMs + gotMs) / 2000 - serverSeconds;
}

/// True when the clocks differ by more than 2 minutes (the panel's own limit for sign-in codes).
bool clockFarOff(double? skew) => skew != null && skew.abs() > clockFar;

/// "6 h 2 min", "3 min", "2 days 4 h": how far apart, in words.
String skewAmount(num seconds) {
  final s = seconds.abs().round();
  final d = s ~/ 86400, h = (s % 86400) ~/ 3600, m = (s % 3600) ~/ 60;
  if (d > 0) return h > 0 ? '$d day${d == 1 ? '' : 's'} $h h' : '$d day${d == 1 ? '' : 's'}';
  if (h > 0) return m > 0 ? '$h h $m min' : '$h h';
  return '${m < 1 ? 1 : m} min';
}

/// "The server's clock is 6 h 2 min behind your phone's."
String skewSentence(double skew) => 'The server\'s clock is ${skewAmount(skew)} ${skew > 0 ? 'behind' : 'ahead of'} your phone\'s.';

/// The warning card on Home. [onFix] is null when this phone may not set the clock (then it says who can, and [onOpen]
/// opens Date & time when there is one).
class ClockSkewCard extends StatelessWidget {
  final double skew;
  final bool busy;
  final VoidCallback? onFix, onOpen;
  final VoidCallback onHide;
  const ClockSkewCard({super.key, required this.skew, required this.onHide, this.onFix, this.onOpen, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(Icons.schedule_rounded, c.warn, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(skewSentence(skew), style: TextStyle(color: c.ink, fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(onFix != null
                    ? 'Package updates, sign-in codes and certificates fail until it is right. Fix the clock sets it to your phone\'s time, turns network time on and saves it.'
                    : 'Package updates, sign-in codes and certificates fail until it is right. An administrator can fix it from their phone or the web panel.',
                style: TextStyle(color: c.muted, fontSize: 12.5, height: 1.3)),
          ])),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
          TextButton(onPressed: busy ? null : onHide, child: const Text('Not now')),
          if (onFix == null && onOpen != null) OutlinedButton(onPressed: onOpen, child: const Text('Date & time')),
          if (onFix != null)
            FilledButton.icon(
              onPressed: busy ? null : onFix,
              icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.update_rounded, size: 18),
              label: const Text('Fix the clock'),
            ),
        ]),
      ])),
    );
  }
}
