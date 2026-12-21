import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'journal.dart';
import 'ui.dart';
import 'tips.dart';

/// The system journal (panel 7.9.46, the web's Logs explorer of 7.9.44; app 0.67.0). Read only.
/// A chart of how many entries match over time (errors, warnings and the rest stacked): tap a bar to see just that
/// stretch. The newest entries below it, newest first, with new ones added every 10 seconds unless zoomed. Tap an entry
/// for its details, everything around that moment, or only its source.
class JournalPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  final List<int>? window; // [start, end] on the panel clock: open zoomed there (a monitor's failure)
  final String? title;
  const JournalPage({super.key, required this.client, required this.serverName, required this.onRevoked, this.window, this.title});
  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  String range = '24h';
  int priority = 6;
  String source = '';
  String q = '';
  List<int>? win;
  int lines = 200;
  JournalList? list;
  List<JournalEntry> entries = []; // oldest first, as the panel sends them
  JournalVolume? vol;
  String? error, volError;
  bool loading = true, live = true;
  int seq = 0;
  Timer? timer;
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    final w = widget.window;
    if (w != null && w.length == 2 && w[1] - w[0] >= journalMinWindow) { win = w; priority = -1; }
    _load();
    timer = Timer.periodic(const Duration(seconds: 10), (_) => _tail());
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<bool> _err(Object e, int my, {bool chart = false}) async {
    if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return true; }
    if (!mounted || my != seq) return true;
    final msg = e is ApiError ? e.message : 'Could not reach the server.';
    setState(() { if (chart) { volError = msg; } else { error = msg; loading = false; } });
    return false;
  }

  Future<void> _load() async {
    final my = ++seq;
    final w = win;
    setState(() { loading = true; error = null; volError = null; });
    unawaited(() async {
      try {
        final v = await widget.client.journalVolume(range, priority: priority, source: source, q: q, start: w?[0], end: w?[1]);
        if (mounted && my == seq) setState(() => vol = v);
      } catch (e) { await _err(e, my, chart: true); }
    }());
    try {
      final l = await widget.client.journal(range, priority: priority, source: source, q: q, start: w?[0], end: w?[1], lines: lines);
      if (!mounted || my != seq) return;
      setState(() { list = l; entries = l.entries; loading = false; });
    } catch (e) { await _err(e, my); }
  }

  /// New entries since the newest shown, while not zoomed.
  Future<void> _tail() async {
    final l = list;
    if (!live || win != null || l == null || l.cursor.isEmpty || loading || !mounted) return;
    final my = seq;
    try {
      final n = await widget.client.journal(range, priority: priority, source: source, q: q, lines: 200, after: l.cursor);
      if (!mounted || my != seq || n.entries.isEmpty) return;
      setState(() {
        final all = [...entries, ...n.entries];
        entries = all.length > maxJournalEntries ? all.sublist(all.length - maxJournalEntries) : all;
        list = JournalList(entries, n.cursor, l.lines, l.more);
      });
    } catch (_) {} // the next tick tries again; a real problem shows on refresh
  }

  void _set(void Function() f) {
    setState(() { f(); list = null; entries = []; vol = null; });
    _load();
  }

  int get _nowSec => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  /// The window the chart shows: zoomed, or the range up to now (boot: as the chart says).
  (int, int)? get _span {
    final w = win;
    if (w != null) return (w[0], w[1]);
    final v = vol;
    return v == null ? null : (v.from, v.to);
  }

  void _zoomTo(int a, int b) {
    if (b - a < journalMinWindow) { final m = (a + b) ~/ 2; a = m - journalMinWindow ~/ 2; b = a + journalMinWindow; }
    _set(() => win = [a, b]);
  }

  void _zoomOut() {
    final w = win;
    if (w == null) return;
    final span = (w[1] - w[0]) * 2;
    final full = journalRangeSeconds[range];
    if (full != null && span >= full) { _set(() => win = null); return; }
    var s = (w[0] + w[1]) ~/ 2 - span ~/ 2, e = s + span;
    final now = _nowSec;
    if (e > now) { s -= e - now; e = now; }
    _set(() => win = [s, e]);
  }

  void _around(int ms) {
    final t = ms ~/ 1000;
    search.clear();
    _set(() { source = ''; q = ''; priority = -1; win = [t - 300, t + 300]; });
  }

  String _hm(DateTime t, {bool secs = false}) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}${secs ? ':${two(t.second)}' : ''}';
  }

  String _day(DateTime t) {
    const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${mo[t.month - 1]}';
  }

  String _window(int a, int b) {
    final x = DateTime.fromMillisecondsSinceEpoch(a * 1000), y = DateTime.fromMillisecondsSinceEpoch(b * 1000);
    final sameDay = x.year == y.year && x.month == y.month && x.day == y.day;
    return '${_day(x)} ${_hm(x)} to ${sameDay ? '' : '${_day(y)} '}${_hm(y)}';
  }

  Future<void> _pickSource() async {
    List<String>? names;
    String? failed;
    try { names = await widget.client.journalSources(); } catch (e) { failed = e is ApiError ? e.message : 'Could not reach the server.'; }
    if (!mounted) return;
    var filter = '';
    final picked = await showModalBottomSheet<String>(context: context, showDragHandle: true, isScrollControlled: true, builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final shown = [for (final n in names ?? const <String>[]) if (filter.isEmpty || n.toLowerCase().contains(filter)) n];
        return SafeArea(child: SizedBox(height: MediaQuery.of(ctx).size.height * 0.7, child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: TextField(
            onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search,
            decoration: const InputDecoration(hintText: 'Find a source', prefixIcon: Icon(Icons.search_rounded)),
            onChanged: (v) => set(() => filter = v.trim().toLowerCase()),
          )),
          if (failed != null) Padding(padding: const EdgeInsets.all(16), child: Notice(failed)),
          Expanded(child: ListView(children: [
            ListTile(leading: const Icon(Icons.all_inclusive_rounded), title: const Text('Every source'), onTap: () => Navigator.pop(ctx, '')),
            for (final n in shown.take(300)) ListTile(title: Text(n), selected: n == source, onTap: () => Navigator.pop(ctx, n)),
          ])),
        ])));
      },
    ));
    if (picked != null && picked != source) _set(() => source = picked);
  }

  Future<void> _open(JournalEntry e) async {
    final f = e.c.isEmpty ? null : widget.client.journalEntry(e.c);
    final go = await showModalBottomSheet<String>(context: context, showDragHandle: true, isScrollControlled: true, builder: (ctx) => SafeArea(
      child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85), child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            _Dot(level: prioLevel(e.p)),
            const SizedBox(width: 8),
            Expanded(child: Text('${prioName(e.p)} · ${_day(e.time)} ${_hm(e.time, secs: true)}', style: TextStyle(color: ctx.c.ink, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 10),
          SelectableText(e.m, style: TextStyle(color: ctx.c.ink, fontFamily: 'monospace', fontSize: 13)),
          const SizedBox(height: 12),
          if (f != null) FutureBuilder<JournalDetail>(future: f, builder: (ctx, s) {
            if (s.hasError) return Text(s.error is ApiError ? (s.error as ApiError).message : 'Could not load the details.', style: TextStyle(color: ctx.c.muted, fontSize: 13));
            final d = s.data;
            if (d == null) return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
            return Table(columnWidths: const {0: IntrinsicColumnWidth()}, children: [
              for (final kv in d.fields.entries)
                if (kv.key != 'PRIORITY')
                  TableRow(children: [
                    Padding(padding: const EdgeInsets.fromLTRB(0, 3, 12, 3), child: Text(fieldWords[kv.key] ?? kv.key, style: TextStyle(color: ctx.c.muted, fontSize: 12.5))),
                    Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: SelectableText(kv.value, style: TextStyle(color: ctx.c.ink, fontSize: 12.5, fontFamily: 'monospace'))),
                  ]),
            ]);
          }),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.tonal(onPressed: () => Navigator.pop(ctx, 'around'), child: const Text('Everything around this time')),
            if (e.u.isNotEmpty && e.u != source) OutlinedButton(onPressed: () => Navigator.pop(ctx, 'source'), child: Text('Only ${e.u}')),
            OutlinedButton(onPressed: () async {
              await Clipboard.setData(ClipboardData(text: '${e.time.toIso8601String()} ${e.u}: ${e.m}'));
              if (ctx.mounted) Navigator.pop(ctx, 'copied');
            }, child: const Text('Copy')),
          ]),
          Padding(padding: const EdgeInsets.only(top: 10), child: Text('Around this time: five minutes either side, from every source, at every priority.',
              style: TextStyle(color: ctx.c.muted, fontSize: 12))),
        ]),
      )),
    ));
    if (!mounted) return;
    if (go == 'around') _around(e.t);
    if (go == 'source') _set(() => source = e.u);
    if (go == 'copied') ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final v = vol, span = _span, w = win;
    final shown = entries.reversed.toList(); // newest first
    final longSpan = span != null && span.$2 - span.$1 > 86400;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading(widget.title ?? 'Logs', subtitle: widget.serverName),
          if (widget.window == null) const ScreenTip('logs'),   // 0.72.0
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final r in journalRanges) ButtonSegment(value: r, label: Text(journalRangeLabels[r]!))],
            selected: w == null ? {range} : const <String>{},
            emptySelectionAllowed: true,
            onSelectionChanged: (s) { if (s.isNotEmpty) _set(() { range = s.first; win = null; }); },
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final (p, label) in prioChoices)
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(label), selected: priority == p, onSelected: (_) { if (priority != p) _set(() => priority = p); })),
            InputChip(
              avatar: const Icon(Icons.filter_list_rounded, size: 18),
              label: Text(source.isEmpty ? 'Every source' : source),
              selected: source.isNotEmpty,
              onPressed: _pickSource,
              onDeleted: source.isEmpty ? null : () => _set(() => source = ''),
            ),
          ])),
          const SizedBox(height: 10),
          TextField(
            controller: search,
            onTapOutside: (_) => hideKeyboard(),
            textInputAction: TextInputAction.search,
            maxLength: 100,
            decoration: InputDecoration(
              hintText: 'Search the messages', prefixIcon: const Icon(Icons.search_rounded), counterText: '',
              suffixIcon: q.isEmpty ? null : IconButton(tooltip: 'Clear the search', icon: const Icon(Icons.close_rounded), onPressed: () { search.clear(); _set(() => q = ''); }),
            ),
            onSubmitted: (s) { final t = s.trim(); if (t != q) _set(() => q = t); },
          ),
          const SizedBox(height: 12),
          if (w != null)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(padding: const EdgeInsets.fromLTRB(14, 8, 8, 8), child: Row(children: [
              Icon(Icons.zoom_in_rounded, color: c.brand, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(_window(w[0], w[1]), style: TextStyle(color: c.ink, fontSize: 13.5, fontWeight: FontWeight.w600))),
              TextButton(onPressed: _zoomOut, child: const Text('Zoom out')),
              TextButton(onPressed: () => _set(() => win = null), child: const Text('Back')),
            ]))),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Entries over time', style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
              if (v != null) Pill('${v.total}${v.partial ? '+' : ''}', c.muted),
            ]),
            const SizedBox(height: 4),
            Text(volError ?? (v == null ? 'Counting…' : '${v.errors} errors · ${v.warnings} warnings${v.partial ? ' · counting stopped early, zoom in for an exact count' : ''}'),
                style: TextStyle(color: volError != null ? c.bad : c.muted, fontSize: 12.5)),
            const SizedBox(height: 8),
            if (v != null && span != null) ...[
              Semantics(
                label: 'Entries over time: ${v.total} in all, ${v.errors} errors, ${v.warnings} warnings. Tap a bar to see just that time.',
                container: true,
                child: SizedBox(height: 96, child: LayoutBuilder(builder: (ctx, box) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (t) {
                    final x = (t.localPosition.dx / math.max(1.0, box.maxWidth)).clamp(0.0, 1.0);
                    final at = span.$1 + (x * (span.$2 - span.$1)).round();
                    final b = v.buckets.lastWhere((b) => b.t <= at, orElse: () => v.buckets.isEmpty ? const JournalBucket(0, 0, 0, 0) : v.buckets.first);
                    if (b.t > 0) _zoomTo(math.max(b.t, span.$1), math.min(b.t + v.step, span.$2));
                  },
                  child: CustomPaint(size: Size(box.maxWidth, box.maxHeight), painter: _BarsPainter(
                      v: v, start: span.$1, end: span.$2, err: c.bad, warn: c.warn, other: c.brand.withAlpha(150), grid: c.border)),
                ))),
              ),
              Padding(padding: const EdgeInsets.only(top: 4), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (var i = 0; i < 3; i++)
                  Builder(builder: (_) {
                    final t = DateTime.fromMillisecondsSinceEpoch((span.$1 + (span.$2 - span.$1) * i ~/ 2) * 1000);
                    return Text(longSpan ? _day(t) : _hm(t), style: TextStyle(color: c.muted, fontSize: 11));
                  }),
              ])),
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Tap a bar to see just that time.', style: TextStyle(color: c.muted, fontSize: 12))),
            ],
          ])),
          const SizedBox(height: 12),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && list == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (list != null) ...[
            Row(children: [
              Expanded(child: Text(
                  entries.isEmpty ? 'No entries match.'
                      : list!.more ? 'The newest ${entries.length}${v != null && v.total > entries.length ? ' of ${v.total}${v.partial ? '+' : ''}' : ''}. Tap a bar for older ones.'
                      : '${entries.length} entries.',
                  style: TextStyle(color: c.muted, fontSize: 12.5))),
              if (w == null) Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Live', style: TextStyle(color: c.muted, fontSize: 12.5)),
                Switch(value: live, onChanged: (x) => setState(() => live = x)),
              ]),
            ]),
            const SizedBox(height: 4),
            for (final e in shown)
              _Row(e: e, longSpan: longSpan, day: _day, hm: _hm, onTap: () => _open(e)),
            if (list!.more && lines < maxJournalEntries)
              Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton(
                  onPressed: () => _set(() => lines = maxJournalEntries), child: const Text('Show the newest 500'))),
          ],
        ]),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final String level;
  const _Dot({required this.level});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final col = level == 'err' ? c.bad : level == 'warn' ? c.warn : c.muted;
    return Icon(level == 'err' ? Icons.error_rounded : level == 'warn' ? Icons.warning_amber_rounded : Icons.circle, size: level == 'other' ? 8 : 16, color: col);
  }
}

class _Row extends StatelessWidget {
  final JournalEntry e;
  final bool longSpan;
  final String Function(DateTime) day;
  final String Function(DateTime, {bool secs}) hm;
  final VoidCallback onTap;
  const _Row({required this.e, required this.longSpan, required this.day, required this.hm, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final lv = prioLevel(e.p);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 22, child: Padding(padding: const EdgeInsets.only(top: 2), child: Center(child: _Dot(level: lv)))),
          const SizedBox(width: 6),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${longSpan ? '${day(e.time)} ' : ''}${hm(e.time, secs: true)}${e.u.isEmpty ? '' : '  ·  ${e.u}'}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
            const SizedBox(height: 2),
            Text(e.m, maxLines: 4, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: lv == 'err' ? c.bad : c.ink, fontSize: 13, fontFamily: 'monospace', height: 1.3)),
          ])),
        ]),
      ),
    );
  }
}

/// The chart: one bar per bucket, errors at the bottom, then warnings, then the rest.
class _BarsPainter extends CustomPainter {
  final JournalVolume v;
  final int start, end;
  final Color err, warn, other, grid;
  _BarsPainter({required this.v, required this.start, required this.end, required this.err, required this.warn, required this.other, required this.grid});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawLine(Offset(0, h - 0.5), Offset(w, h - 0.5), Paint()..color = grid..strokeWidth = 1);
    final peak = math.max(1, v.peak);
    final span = math.max(1, end - start);
    double x(int t) => (t - start) / span * w;
    final bw = math.max(1.5, w * v.step / span - 1);
    for (final b in v.buckets) {
      if (b.total == 0) continue;
      final x0 = math.max(0.0, x(b.t)), x1 = math.min(w, x(b.t) + bw);
      if (x1 <= x0) continue;
      var base = h;
      for (final (n, col) in [(b.err, err), (b.warn, warn), (b.other, other)]) {
        if (n == 0) continue;
        final hh = math.max(1.0, n / peak * (h - 4));
        canvas.drawRect(Rect.fromLTRB(x0, base - hh, x1, base), Paint()..color = col);
        base -= hh;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter o) => o.v != v || o.start != start || o.end != end || o.err != err;
}
