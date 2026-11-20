import 'package:material_ui/material_ui.dart';
import 'health.dart';
import 'models.dart';
import 'ui.dart';

/// Why the health score is what it is: every point taken off, and what is fine. Worked out on the phone from the summary.
class HealthPage extends StatelessWidget {
  final Summary summary;
  final String serverName;
  const HealthPage({super.key, required this.summary, required this.serverName});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final h = healthScore(summary);
    final col = h.level == 'ok' ? c.ok : h.level == 'warning' ? c.warn : c.bad;
    return Scaffold(
      appBar: AppBar(title: const Text('Health score')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
        Panel(padding: const EdgeInsets.symmetric(vertical: 22), child: Column(children: [
          SizedBox(width: 120, height: 120, child: Stack(alignment: Alignment.center, children: [
            SizedBox(width: 120, height: 120, child: CircularProgressIndicator(value: h.score / 100, strokeWidth: 9, color: col, backgroundColor: c.border)),
            Text('${h.score}', style: TextStyle(color: c.ink, fontSize: 38, fontWeight: FontWeight.w800)),
          ])),
          const SizedBox(height: 12),
          Text('$serverName - ${h.word}', style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text('Based only on what you can see in the app', style: TextStyle(color: c.muted, fontSize: 12.5)),
        ])),
        const SectionTitle('What lowers it'),
        if (h.reasons.isEmpty) Panel(child: Text('Nothing is lowering the score.', style: TextStyle(color: c.muted)))
        else Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
          for (var i = 0; i < h.reasons.length; i++) ...[
            if (i > 0) const Divider(),
            ListTile(
              leading: IconBadge(Icons.arrow_downward_rounded, c.warn, size: 34),
              title: Text(h.reasons[i], style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
              trailing: Text(i < h.points.length ? '-${h.points[i]}' : '', style: TextStyle(color: c.warn, fontWeight: FontWeight.w800)),
            ),
          ],
        ])),
        const SectionTitle('What keeps it high'),
        if (h.good.isEmpty) Panel(child: Text('Nothing to report.', style: TextStyle(color: c.muted)))
        else Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
          for (var i = 0; i < h.good.length; i++) ...[
            if (i > 0) const Divider(),
            ListTile(
              leading: IconBadge(Icons.check_rounded, c.ok, size: 34),
              title: Text(h.good[i], style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
              trailing: Text('+0', style: TextStyle(color: c.muted, fontWeight: FontWeight.w700)),
            ),
          ],
        ])),
        Padding(padding: const EdgeInsets.only(top: 12), child: Text('Starts at 100. Each item shows exactly how much it takes off. The score is a summary; the alerts and screens have the details.', style: TextStyle(color: c.muted, fontSize: 12.5))),
      ]),
    );
  }
}
