import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';
import 'ui.dart';

class ServicesPage extends StatefulWidget {
  final PanelClient client;
  final bool canChange; // false for viewers and look-only phones
  const ServicesPage({super.key, required this.client, required this.canChange});
  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  List<UnitInfo> all = const [];
  String query = '';
  UnitFilter filter = UnitFilter.services;
  String? error;
  bool loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final r = await widget.client.units();
      if (mounted) setState(() { all = r; error = null; loading = false; });
    } on ApiError catch (e) {
      if (mounted) setState(() { error = e.message; loading = false; });
    }
  }

  String _label(UnitFilter f) => switch (f) { UnitFilter.services => 'Services', UnitFilter.failed => 'Failed', UnitFilter.all => 'All units' };

  @override
  Widget build(BuildContext context) {
    final shown = filterUnits(all, query, filter);
    final failedCount = all.where((u) => u.failed).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Services')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search services'),
            onChanged: (v) => setState(() => query = v),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final f in UnitFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f == UnitFilter.failed && failedCount > 0 ? '${_label(f)} ($failedCount)' : _label(f)),
                  selected: filter == f,
                  onSelected: (_) => setState(() => filter = f),
                ),
              ),
          ]),
        ),
        if (error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Notice(error!)),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: shown.isEmpty
                      ? ListView(children: const [Padding(padding: EdgeInsets.all(40), child: Center(child: Text('Nothing to show.', style: TextStyle(color: Palette.muted))))])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: shown.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final u = shown[i];
                            return Card(
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => showModalBottomSheet(
                                  context: context, isScrollControlled: true,
                                  builder: (_) => _UnitSheet(unit: u, client: widget.client, canChange: widget.canChange, onChanged: _load),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  child: Row(children: [
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                                      if (u.description.isNotEmpty)
                                        Text(u.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Palette.muted, fontSize: 12.5)),
                                    ])),
                                    const SizedBox(width: 10),
                                    unitPill(u.active, u.sub),
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
                ),
        ),
      ]),
    );
  }
}

class _UnitSheet extends StatefulWidget {
  final UnitInfo unit;
  final PanelClient client;
  final bool canChange;
  final Future<void> Function() onChanged;
  const _UnitSheet({required this.unit, required this.client, required this.canChange, required this.onChanged});
  @override
  State<_UnitSheet> createState() => _UnitSheetState();
}

class _UnitSheetState extends State<_UnitSheet> {
  String logs = 'Loading logs...';
  bool busy = false;

  @override
  void initState() { super.initState(); _logs(); }

  Future<void> _logs() async {
    try {
      final t = await widget.client.unitLogs(widget.unit.name);
      if (mounted) setState(() => logs = t.trim().isEmpty ? 'No log lines.' : t);
    } on ApiError catch (e) {
      if (mounted) setState(() => logs = e.message);
    }
  }

  Future<void> _act(String action) async {
    final n = widget.unit.name;
    final risky = isRiskyUnit(n) && action != 'start';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${action[0].toUpperCase()}${action.substring(1)} $n?'),
        content: Text(risky ? 'This service carries your connection to the panel or the network. Doing this may cut the phone off until it is started again from the server.' : 'The panel will run this now.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    String msg;
    try {
      await widget.client.serviceAction(n, action);
      msg = 'Done: $action $n';
    } on ApiError catch (e) {
      msg = e.message;
    }
    if (!mounted) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    await Future.delayed(const Duration(seconds: 1));
    await widget.onChanged();
    await _logs();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.unit;
    return DraggableScrollableSheet(
      expand: false, initialChildSize: 0.8, maxChildSize: 0.95,
      builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Row(children: [
          Expanded(child: Text(u.name, style: const TextStyle(color: Palette.ink, fontSize: 20, fontWeight: FontWeight.w800))),
          unitPill(u.active, u.sub),
        ]),
        if (u.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(u.description, style: const TextStyle(color: Palette.muted))),
        if (u.fileState.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text('At boot: ${u.fileState}', style: const TextStyle(color: Palette.muted, fontSize: 12.5))),
        const SizedBox(height: 16),
        if (widget.canChange)
          Row(children: [
            Expanded(child: FilledButton(onPressed: busy ? null : () => _act('restart'), child: const Text('Restart'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: busy || u.running ? null : () => _act('start'), child: const Text('Start'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: busy || !u.running ? null : () => _act('stop'), child: const Text('Stop'))),
          ])
        else
          const Notice('Look only: this phone cannot change services.', color: Palette.muted),
        if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        const SectionTitle('Recent log lines'),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Palette.code, borderRadius: BorderRadius.circular(14)),
          child: SelectableText(logs, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Palette.ink, height: 1.35)),
        ),
      ]),
    );
  }
}
