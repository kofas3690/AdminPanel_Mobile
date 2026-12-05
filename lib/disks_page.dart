import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'disks.dart';
import 'models.dart';
import 'ui.dart';

/// Disk health (panel 6.55.0): the last SMART reading, worst disk first. Looking only.
class DisksPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const DisksPage({super.key, required this.client, required this.serverName, required this.onRevoked});
  @override
  State<DisksPage> createState() => _DisksPageState();
}

class _DisksPageState extends State<DisksPage> {
  DiskReport? r;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.disks();
      if (mounted) setState(() { r = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) {
        await widget.onRevoked();
        return;
      }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load disk health.');
    }
    if (mounted) setState(() => loading = false);
  }

  Color _col(BuildContext context, String status) {
    final c = context.c;
    return switch (status) { 'ok' => c.ok, 'warning' => c.warn, 'failing' => c.bad, _ => c.muted };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = r;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Disk health', subtitle: widget.serverName),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (x != null) ...[
            Panel(child: Row(children: [
              IconBadge(Icons.storage_rounded, x.count('failing') > 0 ? c.bad : x.count('warning') > 0 ? c.warn : c.ok, size: 48),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.headline, style: TextStyle(color: c.ink, fontSize: 17, fontWeight: FontWeight.w700)),
                Text(x.checked == null ? 'The panel reads the disks a minute after it starts, then every hour.' : 'Read ${formatAge(now - x.checked!)}. The panel reads them every hour.',
                    style: TextStyle(color: c.muted, fontSize: 13)),
              ])),
            ])),
            if (x.installed == false)
              Padding(padding: const EdgeInsets.only(top: 12), child: Notice('Install smartmontools on the server (sudo ${widget.client.packageTool} install smartmontools) to see disk health.', color: c.muted)),
            for (final d in x.disks) Padding(padding: const EdgeInsets.only(top: 12), child: _disk(context, d)),
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('The same reading as Storage, Health on the web panel, where you can also ask for a fresh one. Virtual and cloud disks usually have no SMART.', style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }

  Widget _disk(BuildContext context, DiskHealth d) {
    final c = context.c;
    final facts = <(String, String)>[
      if (d.size > 0) ('Size', formatBytes(d.size)),
      if (d.temp != null) ('Temperature', '${d.temp} °C'),
      if (d.age != null) ('Powered on', d.age!),
      if (d.cycles != null) ('Power cycles', '${d.cycles}'),
      if (d.wear != null) ('Wear', '${d.wear}% of its rated life'),
    ];
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(d.device, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15.5)),
        Pill(d.word, _col(context, d.status)),
      ]),
      Text('${d.kindWord}${d.model.isEmpty ? '' : ' - ${d.model}'}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
      if (facts.isNotEmpty) const SizedBox(height: 8),
      for (final f in facts)
        Padding(padding: const EdgeInsets.only(top: 2), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(f.$1, style: TextStyle(color: c.muted, fontSize: 13))),
          Expanded(child: Text(f.$2, style: TextStyle(color: c.ink, fontSize: 13))),
        ])),
      if (d.reasons.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final t in d.reasons) Padding(padding: const EdgeInsets.only(top: 2), child: Text(t, style: TextStyle(color: d.status == 'failing' ? c.bad : d.status == 'warning' ? c.warn : c.muted, fontSize: 13))),
      ],
    ]));
  }
}
