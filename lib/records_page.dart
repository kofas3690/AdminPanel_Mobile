import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'models.dart';
import 'records.dart';
import 'ui.dart';

/// Records of one server: the audit log (who did what) and the incident timeline (what happened, in order), with a
/// copy-as-CSV / copy-as-text export. Admins only (the panel enforces it; the app only shows it when the panel says so).
/// Every load has a timeout (inside PanelClient) and an error fallback; nothing happens at start-up beyond one guarded load.
class RecordsPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const RecordsPage({super.key, required this.client, required this.serverName, required this.onRevoked});
  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: plainBar(),
        body: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 0), child: Align(alignment: Alignment.centerLeft, child: PageHeading('Activity', subtitle: widget.serverName))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(width: double.infinity, child: SegmentedButton<int>(
              segments: const [ButtonSegment(value: 0, label: Text('Audit log'), icon: Icon(Icons.fact_check_outlined)), ButtonSegment(value: 1, label: Text('Timeline'), icon: Icon(Icons.timeline_rounded))],
              selected: {tab},
              onSelectionChanged: (s) => setState(() => tab = s.first),
            )),
          ),
          Expanded(child: IndexedStack(index: tab, children: [
            _AuditTab(client: widget.client, serverName: widget.serverName, onRevoked: widget.onRevoked),
            _TimelineTab(client: widget.client, serverName: widget.serverName, onRevoked: widget.onRevoked),
          ])),
        ]),
      );
}

Future<void> _copy(BuildContext context, String text, String what) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what copied. Paste it into a note, mail or chat.')));
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not copy to the clipboard.')));
  }
}

Color _sev(BuildContext c, String s) => switch (s) {
      'critical' || 'failed' => c.c.bad,
      'warning' || 'denied' => c.c.warn,
      'ok' => c.c.ok,
      _ => c.c.muted,
    };

// ---------------------------------------------------------------- audit

class _AuditTab extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const _AuditTab({required this.client, required this.serverName, required this.onRevoked});
  @override
  State<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<_AuditTab> {
  static const ranges = {'1h': 'Hour', '24h': '24 h', '7d': '7 days', '30d': '30 days'};
  String range = '24h', result = '', actor = '', action = '', q = '';
  List<AuditRow> rows = [];
  List<String> actors = [];
  List<NamedChoice> actions = [];
  String? cursor, error;
  int matching = 0;
  bool capped = false, loading = true, more = false, _busy = false;
  final _q = TextEditingController();
  int _gen = 0; // a newer filter makes an older, slower answer harmless

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  String get _filterText => [
        'Range: ${ranges[range]}', if (result.isNotEmpty) 'Result: $result', if (actor.isNotEmpty) 'Person: $actor',
        if (action.isNotEmpty) 'Action: ${actions.where((a) => a.name == action).map((a) => a.label).firstOrNull ?? action}', if (q.isNotEmpty) 'Search: $q',
      ].join(' | ');

  Future<void> _load({bool next = false}) async {
    if (next && (cursor == null || _busy)) return;
    final gen = next ? _gen : ++_gen;
    _busy = true;
    if (mounted) setState(() { if (next) { more = true; } else { loading = true; } });
    try {
      final p = await widget.client.audit(actor: actor, action: action, result: result, q: q, range: range, cursor: next ? cursor : null);
      if (!mounted || gen != _gen) return;
      setState(() {
        rows = next ? [...rows, ...p.items].take(maxAuditRows).toList() : p.items;
        cursor = rows.length >= maxAuditRows ? null : p.nextCursor;
        matching = p.matching;
        capped = p.capped;
        if (!next) { actors = p.actors ?? actors; actions = p.actions ?? actions; }
        error = null; loading = false; more = false;
      });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted || gen != _gen) return;
      setState(() {
        error = e.status == 403 ? 'Only administrators can read the audit log.' : e.oldPanel ? 'This panel does not support records. Update the panel to 6.9.0 or newer.' : e.message;
        loading = false; more = false;
      });
    } catch (_) {
      if (mounted && gen == _gen) setState(() { error = 'Something unexpected went wrong while loading the audit log.'; loading = false; more = false; });
    } finally {
      _busy = false;
    }
  }

  void _filterChanged(VoidCallback f) {
    setState(f);
    _load();
  }

  Future<void> _pick(String title, List<(String, String)> options, String current, void Function(String) set) async {
    final v = await showModalBottomSheet<String>(
      context: context, showDragHandle: true, isScrollControlled: true, useSafeArea: true,
      builder: (c) => ListView(shrinkWrap: true, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
        ListTile(title: const Text('Any'), trailing: current.isEmpty ? const Icon(Icons.check) : null, onTap: () => Navigator.pop(c, '')),
        for (final o in options) ListTile(title: Text(o.$2), trailing: current == o.$1 ? const Icon(Icons.check) : null, onTap: () => Navigator.pop(c, o.$1)),
      ]),
    );
    if (v != null && mounted) _filterChanged(() => set(v));
  }

  void _detail(AuditRow r) {
    Widget row(String k, String? v) => v == null || v.isEmpty ? const SizedBox.shrink() : Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 96, child: Text(k, style: TextStyle(color: context.c.muted))),
        Expanded(child: SelectableText(v, style: TextStyle(color: context.c.ink))),
      ]),
    );
    showModalBottomSheet<void>(context: context, showDragHandle: true, isScrollControlled: true, useSafeArea: true, builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(r.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))), Pill(r.result, _sev(context, r.result))]),
        row('When', '${isoUtc(r.t)} (${formatWhen(DateTime.fromMillisecondsSinceEpoch(r.t * 1000))} your time)'),
        row('Person', r.actor),
        row('Target', r.target),
        row('Action code', r.action),
        row('Via', r.via),
        row('Phone', r.phone),
        row('Address', r.ip),
        row('Request ID', r.requestId),
        for (final e in r.detail.entries.where((e) => !const {'name', 'unit', 'via', 'phone', 'request_id'}.contains(e.key))) row(e.key, e.value),
      ]),
    ));
  }

  Future<void> _export() async {
    var mask = true, asCsv = true, working = false;
    String? note;
    await showModalBottomSheet<void>(
      context: context, showDragHandle: true, isScrollControlled: true, useSafeArea: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(sheet).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Export audit log', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('$matching matching entries. $_filterText', style: TextStyle(color: sheet.c.muted, fontSize: 13)),
          const SizedBox(height: 12),
          SegmentedButton<bool>(segments: const [ButtonSegment(value: true, label: Text('CSV')), ButtonSegment(value: false, label: Text('Text'))], selected: {asCsv}, onSelectionChanged: (s) => set(() => asCsv = s.first)),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: mask, onChanged: (v) => set(() => mask = v), title: const Text('Shorten addresses'), subtitle: const Text('203.0.113.7 becomes 203.0.113.x')),
          Text('Secrets, paths and commands are never included: the panel removes them before they reach this phone.', style: TextStyle(color: sheet.c.muted, fontSize: 12.5)),
          if (matching > exportRowCap) Padding(padding: const EdgeInsets.only(top: 8), child: Notice('Too many entries ($matching). Narrow the range or add a filter; an export holds at most $exportRowCap.')),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 8), child: Notice(note!)),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: working || matching == 0 || matching > exportRowCap ? null : () async {
              set(() { working = true; note = null; });
              try {
                final all = <AuditRow>[];
                String? cur;
                do {
                  final p = await widget.client.audit(actor: actor, action: action, result: result, q: q, range: range, cursor: cur, limit: 100);
                  all.addAll(p.items);
                  cur = p.nextCursor;
                } while (cur != null && all.length < exportRowCap);
                final text = asCsv ? auditCsv(all, maskAddresses: mask) : auditText(all, maskAddresses: mask, serverName: widget.serverName, filters: _filterText);
                if (sheet.mounted) {
                  await _copy(sheet, text, asCsv ? 'CSV (${all.length} rows)' : 'Report (${all.length} entries)');
                }
              } on ApiError catch (e) {
                if (e.unauthorised) { await widget.onRevoked(); return; }
                if (sheet.mounted) set(() => note = e.message);
              } catch (_) {
                if (sheet.mounted) set(() => note = 'The export could not be built.');
              }
              if (sheet.mounted) set(() => working = false);
            },
            icon: working ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.copy_rounded),
            label: Text(working ? 'Building...' : 'Copy to clipboard'),
          )),
        ]),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
        Wrap(spacing: 8, runSpacing: 0, children: [
          for (final e in ranges.entries) ChoiceChip(label: Text(e.value), selected: range == e.key, onSelected: (_) => _filterChanged(() => range = e.key)),
        ]),
        Wrap(spacing: 8, runSpacing: 0, children: [
          for (final e in const {'': 'All results', 'failed': 'Failed', 'denied': 'Refused'}.entries) ChoiceChip(label: Text(e.value), selected: result == e.key, onSelected: (_) => _filterChanged(() => result = e.key)),
          ActionChip(avatar: const Icon(Icons.person_outline, size: 18), label: Text(actor.isEmpty ? 'Person' : actor), onPressed: () => _pick('Person', [for (final a in actors) (a, a)], actor, (v) => actor = v)),
          ActionChip(avatar: const Icon(Icons.bolt_outlined, size: 18), label: Text(action.isEmpty ? 'Action' : actions.where((a) => a.name == action).map((a) => a.label).firstOrNull ?? action), onPressed: () => _pick('Action', [for (final a in actions) (a.name, a.label)], action, (v) => action = v)),
        ]),
        const SizedBox(height: 8),
        TextField(onTapOutside: (_) => hideKeyboard(),
          controller: _q, textInputAction: TextInputAction.search, maxLength: 80,
          decoration: InputDecoration(
            hintText: 'Search person, action or target', prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), counterText: '', isDense: true,
            suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () { _q.clear(); _filterChanged(() => q = ''); }),
          ),
          onSubmitted: (v) => _filterChanged(() => q = v),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(loading ? 'Loading...' : '$matching entries${capped ? ' (the log is very large; the oldest may be missing)' : ''}', style: TextStyle(color: context.c.muted, fontSize: 13))),
          TextButton.icon(onPressed: loading || error != null ? null : _export, icon: const Icon(Icons.ios_share_rounded, size: 18), label: const Text('Export')),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!)),
        if (loading && rows.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
        if (!loading && error == null && rows.isEmpty) Panel(child: Text('Nothing matches. Try a wider range or fewer filters.', style: TextStyle(color: context.c.muted))),
        for (final r in rows) Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _detail(r),
            child: Panel(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                IconBadge(r.failed ? Icons.error_outline_rounded : r.via == 'phone' ? Icons.smartphone_rounded : Icons.fact_check_outlined, _sev(context, r.result)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.target == null ? r.label : '${r.label}: ${r.target}', style: TextStyle(color: context.c.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
                  Text('${r.actor.isEmpty ? 'unknown' : r.actor}${r.via == null ? '' : ' - ${r.via}'}${r.ipMasked == null ? '' : ' - ${r.ipMasked}'}', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
                ])),
                const SizedBox(width: 8),
                Text(formatWhen(DateTime.fromMillisecondsSinceEpoch(r.t * 1000)), style: TextStyle(color: context.c.muted, fontSize: 11.5)),
              ]),
            ),
          ),
        ),
        if (cursor != null) Padding(padding: const EdgeInsets.only(top: 4), child: Center(child: more ? const CircularProgressIndicator() : TextButton(onPressed: () => _load(next: true), child: const Text('Load older entries')))),
        if (rows.length >= maxAuditRows && cursor == null && matching > rows.length) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing the newest $maxAuditRows. Narrow the range to see more.', style: TextStyle(color: context.c.muted, fontSize: 13))),
      ]),
    );
  }
}

// ---------------------------------------------------------------- timeline

class _TimelineTab extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const _TimelineTab({required this.client, required this.serverName, required this.onRevoked});
  @override
  State<_TimelineTab> createState() => _TimelineTabState();
}

class _TimelineTabState extends State<_TimelineTab> {
  List<Incident> incidents = [];
  Incident? picked; // null = the last 24 hours
  Timeline? tl;
  String? error;
  bool loading = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int get _now => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  Future<void> _load() async {
    final gen = ++_gen;
    if (mounted) setState(() => loading = true);
    try {
      List<Incident> inc = incidents;
      try {
        inc = await widget.client.incidents();
      } on ApiError catch (e) {
        if (e.unauthorised || e.status == 403) rethrow; // the list is a convenience; the timeline itself still works
      }
      final p = picked;
      // The panel's clock decides what exists; a few minutes of padding around an incident shows what led up to it and what followed.
      final to = p == null ? _now : p.end + 1800;
      final from = p == null ? to - 86400 : p.start - 600;
      final t = await widget.client.timeline(from: from, to: to > from ? to : from + 1);
      if (!mounted || gen != _gen) return;
      setState(() { incidents = inc; tl = t; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted || gen != _gen) return;
      setState(() {
        error = e.status == 403 ? 'Only administrators can read the timeline.' : e.oldPanel ? 'This panel does not support records. Update the panel to 6.9.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted && gen == _gen) setState(() { error = 'Something unexpected went wrong while loading the timeline.'; loading = false; });
    }
  }

  void _pickIncident(Incident? i) {
    setState(() => picked = i);
    _load();
  }

  Future<void> _export() async {
    final t = tl;
    if (t == null) return;
    var asCsv = false;
    await showModalBottomSheet<void>(
      context: context, showDragHandle: true, isScrollControlled: true, useSafeArea: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, set) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(picked == null ? 'Export the last 24 hours' : 'Export incident report', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${t.items.length} entries. Addresses are not part of the timeline. Secrets, paths and commands are never included.', style: TextStyle(color: sheet.c.muted, fontSize: 13)),
          const SizedBox(height: 12),
          SegmentedButton<bool>(segments: const [ButtonSegment(value: false, label: Text('Report')), ButtonSegment(value: true, label: Text('CSV'))], selected: {asCsv}, onSelectionChanged: (s) => set(() => asCsv = s.first)),
          if (t.gaps.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Notice('Incomplete: ${t.gaps.join(' ')}')),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: t.items.isEmpty ? null : () => _copy(sheet, asCsv ? timelineCsv(t) : timelineText(t, serverName: widget.serverName, heading: picked == null ? 'Timeline' : 'Incident report: ${picked!.title}'), asCsv ? 'CSV' : 'Report'),
            icon: const Icon(Icons.copy_rounded), label: const Text('Copy to clipboard'),
          )),
        ]),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = tl;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
        SizedBox(height: 44, child: ListView(scrollDirection: Axis.horizontal, children: [
          Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: const Text('Last 24 hours'), selected: picked == null, onSelected: (_) => _pickIncident(null))),
          for (final i in incidents) Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text('${formatWhen(DateTime.fromMillisecondsSinceEpoch(i.start * 1000))}${i.ongoing ? ' (ongoing)' : ''}'),
              selected: picked?.id == i.id, onSelected: (_) => _pickIncident(i),
            ),
          ),
        ])),
        if (picked != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(picked!.title, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
          const SizedBox(height: 4),
          Text('${picked!.count} alerts, ${picked!.critical} critical${picked!.held > 0 ? ', ${picked!.held} held' : ''}${picked!.targets.isEmpty ? '' : '\n${picked!.targets.join(', ')}'}', style: TextStyle(color: context.c.muted, fontSize: 13)),
        ])),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(loading ? 'Loading...' : '${t?.items.length ?? 0} entries${t?.truncated == true ? ' (cut at the panel limit)' : ''}', style: TextStyle(color: context.c.muted, fontSize: 13))),
          TextButton.icon(onPressed: loading || t == null || error != null ? null : _export, icon: const Icon(Icons.ios_share_rounded, size: 18), label: const Text('Export')),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!)),
        if (t != null) for (final g in t.gaps) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice('Incomplete: $g', color: context.c.warn)),
        if (loading && t == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
        if (t != null && t.items.isEmpty && error == null && !loading) Panel(child: Text('Nothing happened in this period.', style: TextStyle(color: context.c.muted))),
        if (t != null) for (final i in t.items) Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 52, child: Text(isoUtc(i.t).substring(11, 16), style: TextStyle(color: context.c.muted, fontSize: 12.5, fontFeatures: const [FontFeature.tabularFigures()]))),
            Padding(padding: const EdgeInsets.only(top: 4), child: Icon(i.isAction ? Icons.person_rounded : Icons.circle, size: 10, color: i.muted ? context.c.muted : _sev(context, i.severity))),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.title, style: TextStyle(color: i.muted ? context.c.muted : context.c.ink, fontSize: 14, fontWeight: FontWeight.w600)),
              Text([if (i.actor != null) 'by ${i.actor}', if (i.via != null) 'via ${i.via}', if (i.muted) 'held', if (i.detail.isNotEmpty) i.detail].join(' - '), style: TextStyle(color: context.c.muted, fontSize: 12.5)),
            ])),
          ]),
        ),
        if (t != null && t.items.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Times are UTC. Pull down to refresh.', style: TextStyle(color: context.c.muted, fontSize: 12))),
      ]),
    );
  }
}
