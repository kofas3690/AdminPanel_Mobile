import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'disk_forecast.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'freespace.dart';
import 'safety.dart' show Guard;
import 'models.dart' show formatBytes;
import 'ui.dart';

/// How full the disk is and what could give space back. The phone shows the numbers and says where on the web panel the
/// cleaning is done (administrators only). 0.75.8 (panel 7.9.81): an administrator on a full phone can clean the safe ones
/// (the package cache, unpacked update kits, crash reports) here, with one tap. One guarded load; pull down to look again.
class FreeSpacePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  final VoidCallback? onHistory; // opens the disk history chart, when this phone may see it
  final Guard? guard; // with [canClean]: confirm a clean-up with fingerprint or PIN
  final bool canClean;
  final bool forecast; // 0.76.11: when the disk would be full at last week's rate (panel 7.9.90)
  const FreeSpacePage({super.key, required this.client, required this.serverName, required this.onRevoked, this.onHistory, this.guard, this.canClean = false,
      this.forecast = false});
  @override
  State<FreeSpacePage> createState() => _FreeSpacePageState();
}

class _FreeSpacePageState extends State<FreeSpacePage> {
  FreeSpace? data;
  String? error;
  bool loading = true, _inflight = false;
  int _loads = 0; // a pull to refresh loads the forecast again too
  String? cleaning; // the idea being cleaned
  final Map<String, String> _keys = {}; // one Idempotency-Key per idea until it succeeds: a retry is not a second clean-up

  Future<void> _clean(FreeSpaceIdea i) async {
    final g = widget.guard;
    if (g == null || cleaning != null) return;
    final ok = await confirmAction(context, g, ConfirmSpec(
      title: '${i.title}: clean up?',
      action: 'Clean up',
      authReason: 'Free space on ${widget.serverName}',
      impacts: [
        'About ${formatBytes(i.bytes)} goes. ${i.detail}',
        'Nothing installed or running is touched. The server makes these again when it needs them.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() => cleaning = i.id);
    String msg;
    try {
      final r = await widget.client.cleanFreeSpace(i.id, _keys.putIfAbsent(i.id, newIdempotencyKey));
      _keys.remove(i.id);
      msg = r.freedBytes > 0 ? '${r.result} Freed ${formatBytes(r.freedBytes)}.' : r.result;
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      msg = e.message;
    } catch (_) {
      msg = 'Could not reach the server.';
    } finally {
      if (mounted) setState(() => cleaning = null);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    await _load();
  }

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
      setState(() { data = d; error = null; loading = false; _loads++; });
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
          if (widget.forecast && d != null) DiskForecastLoader(key: ValueKey(_loads), client: widget.client),
          if (d != null) FreeSpaceView(data: d, onHistory: widget.onHistory, cleaning: cleaning,
              onClean: widget.canClean && widget.guard != null ? _clean : null),
        ]),
      ),
    );
  }
}

/// The cards themselves, apart from loading, so they can be tested without a server.
class FreeSpaceView extends StatelessWidget {
  final FreeSpace data;
  final VoidCallback? onHistory;
  final void Function(FreeSpaceIdea)? onClean; // 0.75.8: null when this phone may not clean
  final String? cleaning;
  const FreeSpaceView({super.key, required this.data, this.onHistory, this.onClean, this.cleaning});

  static IconData iconFor(String id) => switch (id) {
        'apt_cache' => Icons.inventory_2_rounded,
        'unused_packages' => Icons.delete_sweep_rounded,
        'journal' => Icons.article_rounded,
        'grow_root' => Icons.height_rounded,
        'kits' => Icons.archive_rounded,          // panel 7.9.81
        'crash' => Icons.bug_report_rounded,
        'old_snaps' => Icons.layers_clear_rounded,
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
          Expanded(child: Text(onClean != null ? 'The rest is done on the web panel' : 'Cleaning up is done on the web panel',
              style: TextStyle(color: c.ink, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 6),
        Text(onClean != null
                ? 'Removing packages, old snap versions and growing the volume: open the panel on a computer and choose Storage, Free up space.'
                : 'Open the panel on a computer and choose Storage, Free up space. Only administrators can do it, and nothing is removed without asking first.',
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
        if (i.cleanable && onClean != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: cleaning == null ? () => onClean!(i) : null,
            icon: cleaning == i.id ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cleaning_services_rounded, size: 18),
            label: Text(cleaning == i.id ? 'Cleaning...' : 'Clean up ${formatBytes(i.bytes)}'),
          )))
        else if (i.available && i.where.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('On the web panel: ${i.where}', style: TextStyle(color: c.muted, fontSize: 12.5))),
      ])),
    );
  }
}
