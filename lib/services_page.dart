import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'confirm.dart';
import 'models.dart';
import 'safety.dart';
import 'service_memory.dart';
import 'ui.dart';

class ServicesPage extends StatefulWidget {
  final PanelClient client;
  final bool canChange; // false for viewers and look-only phones
  final String initialQuery; // set when opened from an alert
  final Guard guard;
  final bool dependents; // the panel can say what depends on a service
  final Widget? topBar; // set when shown as the Services tab: the server chip and bell row, with a large title instead of an app bar
  final bool memory; // 0.76.5: the panel reads each service's memory (7.9.88)
  final String openUnit; // 0.76.7: opened from an alert: show this unit's sheet at once (Restart, its memory), when it is there
  final List<UnitInfo>? initialUnits; // tests: skip loading
  const ServicesPage({super.key, required this.client, required this.canChange, required this.guard, this.dependents = false, this.initialQuery = '', this.topBar, this.memory = false,
      this.openUnit = '', this.initialUnits});
  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  List<UnitInfo> all = const [];
  String query = '';
  late final TextEditingController _search = TextEditingController(text: widget.initialQuery);
  UnitFilter filter = UnitFilter.services;
  String? error;
  bool loading = true;
  Map<String, ServiceMemory> mem = const {};
  bool _opened = false; // the alert's unit is opened once, not again after a refresh
  bool byMemory = false; // 0.76.5: biggest memory first

  @override
  void initState() {
    super.initState();
    query = widget.initialQuery;
    if (query.isNotEmpty) filter = UnitFilter.all;   // the unit from an alert may not be a plain service
    final given = widget.initialUnits;
    if (given != null) {
      all = given;
      loading = false;
      _openFromAlert();
    } else {
      _load();
    }
  }

  /// 0.76.7: an alert about one service opens straight into its sheet; the list stays behind it, filtered to that name.
  void _openFromAlert() {
    if (_opened || widget.openUnit.isEmpty) return;
    final hit = all.where((u) => u.name == widget.openUnit).firstOrNull;
    if (hit == null) return; // not there (renamed, removed): the filtered list says so
    _opened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _openSheet(hit); });
  }

  void _openSheet(UnitInfo u) => showAppSheet(
        context: context, isScrollControlled: true,
        builder: (_) => _UnitSheet(unit: u, client: widget.client, canChange: widget.canChange, guard: widget.guard, dependents: widget.dependents, onChanged: _load,
            memory: widget.memory && u.type == 'service'),
      );

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final r = await widget.client.units();
      Map<String, ServiceMemory> m = const {};
      if (widget.memory) {
        try { m = await widget.client.serviceMemory(); } catch (_) {} // the list works without it
      }
      if (mounted) setState(() { all = r; mem = m; error = null; loading = false; });
      if (mounted) _openFromAlert();
    } on ApiError catch (e) {
      if (mounted) setState(() { error = e.message; loading = false; });
    }
  }

  int _count(UnitFilter f) => f == UnitFilter.all ? all.length : f == UnitFilter.failed ? all.where((u) => u.failed).length : all.where((u) => u.type == 'service').length;

  String _label(UnitFilter f) => switch (f) { UnitFilter.services => 'Services', UnitFilter.failed => 'Failed', UnitFilter.all => 'All units' };

  @override
  Widget build(BuildContext context) {
    final shown = filterUnits(all, query, filter);
    if (byMemory) shown.sort((a, b) => (mem[b.name]?.bytes ?? 0).compareTo(mem[a.name]?.bytes ?? 0));
    final failedCount = all.where((u) => u.failed).length;
    final embedded = widget.topBar != null;
    return Scaffold(
      appBar: embedded ? null : AppBar(title: Text('Services')),
      body: Column(children: [
        if (embedded) TabHeader(topBar: widget.topBar!, title: 'Services', subtitle: loading ? null : '${all.where((u) => u.type == 'service').length} services - $failedCount failed'),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search,
            controller: _search,
            decoration: InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search services'),
            onChanged: (v) => setState(() => query = v),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: 16), children: [
            for (final f in UnitFilter.values)
              Padding(
                padding: EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${_label(f)} ${_count(f)}'),
                  selected: filter == f,
                  onSelected: (_) => setState(() => filter = f),
                ),
              ),
            if (mem.isNotEmpty)
              FilterChip(label: const Text('Biggest memory first'), selected: byMemory, onSelected: (v) => setState(() => byMemory = v)),
          ]),
        ),
        if (error != null) Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 8), child: Notice(error!)),
        Expanded(
          child: loading
              ? Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: shown.isEmpty
                      ? ListView(children: [Padding(padding: EdgeInsets.all(40), child: Center(child: Text('Nothing to show.', style: TextStyle(color: context.c.muted))))])
                      // 0.76.0: on a tablet two services to a row (TwoUp.rows); one on a phone, as before
                      : LayoutBuilder(builder: (context, box) {
                          final wide = TwoUp.rows(shown.length, box.maxWidth - 32) < shown.length;
                          return ListView.separated(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + navRoom(context)),
                          itemCount: TwoUp.rows(shown.length, box.maxWidth - 32),
                          separatorBuilder: (_, __) => SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            if (wide) {
                              return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Expanded(child: _unitCard(shown[i * 2])),
                                SizedBox(width: 10),
                                Expanded(child: i * 2 + 1 < shown.length ? _unitCard(shown[i * 2 + 1]) : SizedBox.shrink()),
                              ]));
                            }
                            return _unitCard(shown[i]);
                          },
                        );
                        }),
                ),
        ),
      ]),
    );
  }

  Widget _unitCard(UnitInfo u) {
                            return Card(
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _openSheet(u),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  child: Row(children: [
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                                      if (u.description.isNotEmpty)
                                        Text(u.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12.5)),
                                      if (mem[u.name] != null)
                                        Text('Memory ${mem[u.name]!.words}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: TextStyle(color: mem[u.name]!.notable ? context.c.warn : context.c.muted, fontSize: 12.5)),
                                    ])),
                                    SizedBox(width: 10),
                                    unitPill(context, u.active, u.sub),
                                  ]),
                                ),
                              ),
                            );
  }
}

class _UnitSheet extends StatefulWidget {
  final UnitInfo unit;
  final PanelClient client;
  final bool canChange;
  final Guard guard;
  final bool dependents;
  final Future<void> Function() onChanged;
  final bool memory;
  const _UnitSheet({required this.unit, required this.client, required this.canChange, required this.guard, required this.dependents, required this.onChanged, this.memory = false});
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
    } catch (_) {
      if (mounted) setState(() => logs = 'Could not load the log.');
    }
  }

  Future<void> _act(String action) async {
    final n = widget.unit.name;
    final risky = isRiskyUnit(n) && action != 'start';
    // Stopping or restarting something other services need deserves a warning. A failed lookup never blocks the action.
    final dep = (widget.dependents && action != 'start' && action != 'reload') ? await widget.client.dependents(n) : null;
    if (!mounted) return;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: '${action[0].toUpperCase()}${action.substring(1)} $n?',
      action: '${action[0].toUpperCase()}${action.substring(1)}',
      destructive: action != 'start',
      authReason: '${action[0].toUpperCase()}${action.substring(1)} $n on ${widget.guard.serverName}',
      needs: (c) => c.serviceActions,
      impacts: [
        switch (action) {
          'restart' => 'The service stops and starts again right away. Anything using it is interrupted for a moment.',
          'stop' => 'The service stays stopped until someone starts it again.',
          _ => 'The service is started now.',
        },
        if (dep?.warning != null) dep!.warning!,
        if (risky) 'This service carries your connection to the panel or the network. The phone may lose contact until it is started again from the server.',
        'The panel records who did this.',
      ],
    ));
    if (!ok || !mounted) return;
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
    await Future.delayed(Duration(seconds: 1));
    await widget.onChanged();
    await _logs();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.unit;
    return DraggableScrollableSheet(
      expand: false, initialChildSize: 0.8, maxChildSize: 0.95,
      builder: (_, scroll) => ListView(controller: scroll, padding: EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Row(children: [
          Expanded(child: Text(u.name, style: TextStyle(color: context.c.ink, fontSize: 20, fontWeight: FontWeight.w800))),
          unitPill(context, u.active, u.sub),
        ]),
        if (u.description.isNotEmpty) Padding(padding: EdgeInsets.only(top: 4), child: Text(u.description, style: TextStyle(color: context.c.muted))),
        if (u.fileState.isNotEmpty) Padding(padding: EdgeInsets.only(top: 2), child: Text('At boot: ${u.fileState}', style: TextStyle(color: context.c.muted, fontSize: 12.5))),
        SizedBox(height: 16),
        if (widget.canChange)
          Row(children: [
            Expanded(child: FilledButton(onPressed: busy ? null : () => _act('restart'), child: Text('Restart'))),
            SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: busy || u.running ? null : () => _act('start'), child: Text('Start'))),
            SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: busy || !u.running ? null : () => _act('stop'), child: Text('Stop'))),
          ])
        else
          Notice('Look only: this phone cannot change services.', color: context.c.muted),
        if (busy) Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        if (widget.memory) ServiceMemoryCard(client: widget.client, unit: u.name),
        SectionTitle('Recent log lines'),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(color: context.c.code, borderRadius: BorderRadius.circular(14)),
          child: SelectableText(logs, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: context.c.ink, height: 1.35)),
        ),
      ]),
    );
  }
}
