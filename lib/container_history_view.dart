import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'containers.dart';
import 'ui.dart';

/// A container's CPU, memory and network over the last hour to seven days (panel 7.9.27, the web's History tab).
/// Gaps stay gaps: while the container or the panel was stopped nothing was recorded, and the line breaks there.
class ContainerHistoryCard extends StatefulWidget {
  final PanelClient client;
  final String id;
  final Future<void> Function() onRevoked;
  const ContainerHistoryCard({super.key, required this.client, required this.id, required this.onRevoked});
  @override
  State<ContainerHistoryCard> createState() => _ContainerHistoryCardState();
}

const _rangeWords = {'1h': '1 hour', '6h': '6 hours', '24h': '24 hours', '7d': '7 days'};

class _ContainerHistoryCardState extends State<ContainerHistoryCard> {
  String range = '1h';
  ContainerHistory? h;
  String? error;
  bool loading = true;
  int seq = 0; // only the newest request may change the card

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() { seq++; super.dispose(); }

  Future<void> _load() async {
    final my = ++seq; // loading and error are reset by whoever starts a load (no setState here: initState calls it)
    try {
      final x = await widget.client.containerHistory(widget.id, range);
      if (!mounted || my != seq) return;
      setState(() { h = x; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted || my != seq) return;
      setState(() { error = e.message; loading = false; });
    } catch (_) {
      if (!mounted || my != seq) return;
      setState(() { error = 'Could not load the history.'; loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = h;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final r in containerHistoryRanges) ChoiceChip(label: Text(_rangeWords[r]!), selected: range == r, onSelected: (_) {
          if (r == range) return;
          setState(() { range = r; h = null; loading = true; error = null; });
          _load();
        }),
      ]),
      const SizedBox(height: 8),
      if (error != null) Notice(error!),
      if (d == null && loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (d != null && d.isEmpty)
        Panel(child: Text('Nothing recorded in the last ${_rangeWords[range]}. The panel takes a reading of each running container once a minute.',
            style: TextStyle(color: c.muted, fontSize: 13))),
      if (d != null && !d.isEmpty) ...[
        _chart(context, 'CPU', d, const ['cpu'], [c.brand], d.peakCpu == null ? '' : 'highest ${d.peakCpu!.toStringAsFixed(1)}% of the server',
            yMax: math.max(5.0, (d.maxOf('cpu') ?? 0.0) * 1.15), label: (v) => '${v.round()}%'),
        _chart(context, 'Memory', d, const ['mem'], [c.ok],
            [if (d.peakMem != null) 'highest ${bytesWords(d.peakMem!.round())}', d.memLimit == null ? 'no limit' : 'limit ${bytesWords(d.memLimit!.round())}'].join(', '),
            yMax: math.max(math.max(d.memLimit ?? 0.0, (d.maxOf('mem') ?? 0.0) * 1.15), 1024.0 * 1024), line: d.memLimit, label: (v) => bytesWords(v.round())),
        _chart(context, 'Network', d, const ['rx', 'tx'], [c.brand, c.warn], 'in and out',
            yMax: math.max(1024.0, math.max(d.maxOf('rx') ?? 0.0, d.maxOf('tx') ?? 0.0) * 1.15), label: rateWords, legend: const ['in', 'out']),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(
            'One reading a minute${d.step > 60 ? ', averaged over ${d.step ~/ 60} minutes' : ''}. A break means the container or the panel was stopped. '
            'The history follows the name, so it goes on after Recreate.',
            style: TextStyle(color: c.muted, fontSize: 12))),
      ],
    ]);
  }

  Widget _chart(BuildContext context, String title, ContainerHistory d, List<String> keys, List<Color> colors, String note,
      {required double yMax, double? line, required String Function(double) label, List<String> legend = const []}) {
    final c = context.c;
    final last = d.points.isEmpty ? null : d.points.lastWhere((p) => keys.any((k) => p[k] != null), orElse: () => d.points.last);
    final now = [for (final k in keys) if (last?[k] != null) label(last![k]!)].join(' / ');
    return Padding(padding: const EdgeInsets.only(top: 10), child: Panel(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(title, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
        const Spacer(),
        if (now.isNotEmpty) Flexible(child: Text(now, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontSize: 13, fontWeight: FontWeight.w600))),
      ]),
      if (note.isNotEmpty) Text(note, style: TextStyle(color: c.muted, fontSize: 12)),
      const SizedBox(height: 8),
      SizedBox(height: 120, width: double.infinity, child: CustomPaint(painter: HistoryPainter(
        segments: [for (final k in keys) d.segments(k)], keys: keys, colors: colors, yMax: yMax, line: line,
        tMin: d.points.first.t, tMax: d.points.last.t, grid: c.border, text: c.muted, lineColor: c.bad, label: label))),
      if (legend.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 14, children: [
        for (var i = 0; i < legend.length; i++) Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 12, height: 3, color: colors[i]), const SizedBox(width: 5), Text(legend[i], style: TextStyle(color: c.muted, fontSize: 12)),
        ]),
      ])),
    ])));
  }
}

/// Lines from zero to [yMax], one per key, broken at gaps; an optional dashed [line] (the memory limit).
class HistoryPainter extends CustomPainter {
  static const leftPad = 52.0;
  final List<List<List<HistoryPoint>>> segments; // per key
  final List<String> keys;
  final List<Color> colors;
  final double yMax;
  final double? line;
  final int tMin, tMax;
  final Color grid, text, lineColor;
  final String Function(double) label;
  HistoryPainter({required this.segments, required this.keys, required this.colors, required this.yMax, this.line, required this.tMin,
      required this.tMax, required this.grid, required this.text, required this.lineColor, required this.label});

  @override
  void paint(Canvas canvas, Size size) {
    const top = 6.0, bottom = 4.0;
    final w = math.max(1.0, size.width - leftPad), h = math.max(1.0, size.height - top - bottom);
    double x(int t) => leftPad + ((t - tMin) / math.max(1, tMax - tMin)).clamp(0.0, 1.0) * w;
    double y(double v) => top + (1 - (v / yMax).clamp(0.0, 1.0)) * h;
    final gp = Paint()..color = grid..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final yy = top + f * h;
      canvas.drawLine(Offset(leftPad, yy), Offset(size.width, yy), gp);
      final tp = TextPainter(text: TextSpan(text: label(yMax * (1 - f)), style: TextStyle(color: text, fontSize: 10)), textDirection: TextDirection.ltr)
        ..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(0, (yy - tp.height / 2).clamp(0.0, size.height - tp.height)));
    }
    final l = line;
    if (l != null && l <= yMax) {
      final p = Paint()..color = lineColor..strokeWidth = 1.2;
      for (double xx = leftPad; xx < size.width; xx += 9) {
        canvas.drawLine(Offset(xx, y(l)), Offset(math.min(xx + 5, size.width), y(l)), p);
      }
    }
    for (var i = 0; i < keys.length; i++) {
      final k = keys[i];
      final stroke = Paint()..color = colors[i]..strokeWidth = 2..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
      for (final seg in segments[i]) {
        if (seg.length == 1) {
          canvas.drawCircle(Offset(x(seg.first.t), y(seg.first[k]!)), 2.4, Paint()..color = colors[i]);
          continue;
        }
        final path = Path()..moveTo(x(seg.first.t), y(seg.first[k]!));
        for (final p in seg.skip(1)) { path.lineTo(x(p.t), y(p[k]!)); }
        if (keys.length == 1) {
          final area = Path.from(path)..lineTo(x(seg.last.t), top + h)..lineTo(x(seg.first.t), top + h)..close();
          canvas.drawPath(area, Paint()..color = colors[i].withAlpha(36));
        }
        canvas.drawPath(path, stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant HistoryPainter o) => true;
}
