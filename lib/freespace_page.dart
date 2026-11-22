import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'freespace.dart';
import 'models.dart' show formatBytes;
import 'ui.dart';

/// How full the disk is and what could give space back. Read only: the phone shows the numbers and says where on the web panel the
/// cleaning is done (administrators only). One guarded load with an error fallback; pull down to look again.
class FreeSpacePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  final VoidCallback? onHistory; // opens the disk history chart, when this phone may see it
  const FreeSpacePage({super.key, required this.client, required this.serverName, required this.onRevoked, this.onHistory});
  @override
  State<FreeSpacePage> createState() => _FreeSpacePageState();
}

class _FreeSpacePageState extends State<FreeSpacePage> {
  FreeSpace? data;
  String? error;
  bool loading = true, _inflight = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_inflight) return;
    _inflight = true;
    if (mounted) setState(() => loading = true);
    try {
      final d = await widget.client.freeSpace();
      if (!mounted) return;
      setState(() { data = d; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.oldPanel ? 'This panel does not have the free-space view. Update the panel to 6.27.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading the free-space view.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          PageHeading('Free up space', subtitle: widget.serverName),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && d == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (d != null) FreeSpaceView(data: d, onHistory: widget.onHistory),
        ]),
      ),
    );
  }
}

/// The cards themselves, apart from loading, so they can be tested without a server.
class FreeSpaceView extends StatelessWidget {
  final FreeSpace data;
  final VoidCallback? onHistory;
  const FreeSpaceView({super.key, required this.data, this.onHistory});

  static IconData iconFor(String id) => switch (id) {
        'apt_cache' => Icons.inventory_2_rounded,
        'unused_packages' => Icons.delete_sweep_rounded,
        'journal' => Icons.article_rounded,
        'grow_root' => Icons.height_rounded,
        _ => Icons.storage_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = data.percent;
    final tone = p == null ? c.muted : p >= 95 ? c.bad : p >= 85 ? c.warn : c.ok;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(p == null ? 'Disk' : 'Disk is ${p.round()}% full', style: TextStyle(color: c.ink, fontSize: 17, fontWeight: FontWeight.w800))),
          Pill(p == null ? 'unknown' : p >= 95 ? 'critical' : p >= 85 ? 'getting full' : 'ok', tone),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: p == null ? null : p / 100, minHeight: 10, color: tone, backgroundColor: c.border),
        ),
        const SizedBox(height: 8),
        Text('${formatBytes(data.free)} free of ${formatBytes(data.total)}', style: TextStyle(color: c.muted, fontSize: 13.5)),
        if (data.reclaimable > 0) Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('About ${formatBytes(data.reclaimable)} could be given back.', style: TextStyle(color: c.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
      ])),
      const SizedBox(height: 12),
      for (final i in data.ideas) _card(context, i),
      if (data.removableError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice('The panel could not list unused packages: ${data.removableError}')),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.desktop_windows_rounded, size: 18, color: c.muted),
          const SizedBox(width: 8),
          Expanded(child: Text('Cleaning up is done on the web panel', style: TextStyle(color: c.ink, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 6),
        Text('Open the panel on a computer and choose Storage, Free up space. Only administrators can do it, and nothing is removed without asking first.',
            style: TextStyle(color: c.muted, fontSize: 13)),
        if (onHistory != null) Padding(
          padding: const EdgeInsets.only(top: 10),
          child: OutlinedButton.icon(onPressed: onHistory, icon: const Icon(Icons.show_chart_rounded), label: const Text('See the disk history')),
        ),
      ])),
    ]);
  }

  Widget _card(BuildContext context, FreeSpaceIdea i) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(iconFor(i.id), i.available ? c.brand : c.muted, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.title, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
            const SizedBox(height: 4),
            Pill(i.available ? formatBytes(i.bytes) : 'not available', i.available ? c.ok : c.muted),
          ])),
        ]),
        if (i.detail.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(i.detail, style: TextStyle(color: c.ink, fontSize: 13.5))),
        if (i.examples.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(i.examples.join(', '), style: TextStyle(color: c.muted, fontSize: 12.5)),
        ),
        if (i.available && i.where.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('On the web panel: ${i.where}', style: TextStyle(color: c.muted, fontSize: 12.5))),
      ])),
    );
  }
}
