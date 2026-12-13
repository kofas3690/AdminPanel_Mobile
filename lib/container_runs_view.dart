import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'containers.dart';
import 'containers_page.dart' show toneColor;
import 'ui.dart';

String _when(int t) {
  if (t <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
  String two(int x) => x.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// The runs of a container on a schedule (panel 7.9.30; the web's Runs tab): the newest first, each with when it began,
/// how long it took and how it ended. Tapping one shows what it wrote.
class ContainerRunsCard extends StatefulWidget {
  final PanelClient client;
  final String id, name;
  final Future<void> Function() onRevoked;
  const ContainerRunsCard({super.key, required this.client, required this.id, required this.name, required this.onRevoked});
  @override
  State<ContainerRunsCard> createState() => _ContainerRunsCardState();
}

class _ContainerRunsCardState extends State<ContainerRunsCard> {
  JobRuns? runs;
  String? error;
  bool all = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await widget.client.containerRuns(widget.id);
      if (mounted) setState(() { runs = r; error = null; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load its runs.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = runs;
    if (error != null) return Notice(error!);
    if (r == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
    if (r.runs.isEmpty) {
      return Panel(child: Text('No runs in the journal yet. Run once now starts one.', style: TextStyle(color: c.muted, fontSize: 13)));
    }
    final shown = all ? r.runs : r.runs.take(8).toList();
    return Panel(padding: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: Text(
          '${r.runs.length} run${r.runs.length == 1 ? '' : 's'} in the last 31 days, ${r.failedCount == 0 ? 'none failed' : '${r.failedCount} failed'}.',
          style: TextStyle(color: c.muted, fontSize: 12.5))),
      for (final x in shown) ListTile(
        dense: true,
        title: Text(_when(x.start), style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
        subtitle: Text('${x.status == 'running' ? 'so far ' : ''}${durationWords(x.seconds)} · ${x.lines} line${x.lines == 1 ? '' : 's'}',
            style: TextStyle(color: c.muted, fontSize: 12)),
        trailing: Pill(x.resultWords, toneColor(context, x.tone)),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
            RunLogPage(client: widget.client, id: widget.id, name: widget.name, run: x, onRevoked: widget.onRevoked))),
      ),
      if (!all && r.runs.length > shown.length)
        TextButton(onPressed: () => setState(() => all = true), child: Text('All ${r.runs.length} runs')),
    ]));
  }
}

/// What one run wrote, with systemd's own lines about starting and ending it marked.
class RunLogPage extends StatefulWidget {
  final PanelClient client;
  final String id, name;
  final JobRun run;
  final Future<void> Function() onRevoked;
  const RunLogPage({super.key, required this.client, required this.id, required this.name, required this.run, required this.onRevoked});
  @override
  State<RunLogPage> createState() => _RunLogPageState();
}

class _RunLogPageState extends State<RunLogPage> {
  RunLog? log;
  String? error;
  bool showSystemd = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await widget.client.containerRunLog(widget.id, widget.run.run);
      if (mounted) setState(() { log = l; error = null; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load that run.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final l = log;
    final x = l?.run ?? widget.run;
    String time(double t) {
      final d = DateTime.fromMillisecondsSinceEpoch((t * 1000).round());
      String two(int v) => v.toString().padLeft(2, '0');
      return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
    }
    final lines = l == null ? const <RunLine>[] : l.lines.where((e) => showSystemd || !e.systemd).toList();
    return Scaffold(
      appBar: AppBar(title: Text('${widget.name}: ${_when(widget.run.start)}')),
      body: RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Pill(x.resultWords, toneColor(context, x.tone)),
          const SizedBox(width: 10),
          Expanded(child: Text('${x.status == 'running' ? 'so far ' : 'took '}${durationWords(x.seconds)}', style: TextStyle(color: c.muted))),
        ]),
        const SizedBox(height: 8),
        if (error != null) Notice(error!),
        if (l == null && error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (l != null) ...[
          SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, value: showSystemd, onChanged: (v) => setState(() => showSystemd = v),
              title: const Text("Show systemd's own lines"), subtitle: const Text('About starting and ending the run')),
          if (l.cut > 0) Text('The first ${l.cut} lines are left out: the web panel (its page, Runs) shows more and can download it.',
              style: TextStyle(color: c.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          Panel(child: lines.isEmpty
              ? Text('It wrote nothing.', style: TextStyle(color: c.muted))
              : SelectableText.rich(TextSpan(children: [
                  for (final e in lines) TextSpan(
                    text: '${time(e.t)}  ${e.systemd ? '[systemd] ' : ''}${e.text}\n',
                    style: TextStyle(color: e.systemd ? c.muted : c.ink),
                  ),
                ]), style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.35))),
        ],
      ])),
    );
  }
}
