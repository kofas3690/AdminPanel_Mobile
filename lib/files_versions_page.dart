import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'files.dart';
import 'files_text_page.dart' show offerReload, saveFileText;
import 'models.dart' show formatBytes, formatWhen;
import 'safety.dart' show Guard;
import 'ui.dart';

/// The kept versions of one file (panel 7.9.120): what changed since each, and putting one back. Putting back is a save like
/// any other, so the text it replaces is kept too.
class FileVersionsPage extends StatefulWidget {
  final PanelClient client;
  final String account, path;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const FileVersionsPage({super.key, required this.client, required this.account, required this.path, required this.guard, required this.onRevoked});
  @override
  State<FileVersionsPage> createState() => _FileVersionsPageState();
}

class _FileVersionsPageState extends State<FileVersionsPage> {
  List<FileVersion>? list;
  FileVersion? open;
  FileDiff? diff;
  String? error, done;
  bool loading = true, busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _failed(Object e) async {
    if (e is ApiError && e.unauthorised) {
      await widget.onRevoked();
      return;
    }
    if (mounted) {
      setState(() {
        loading = busy = false;
        error = e is! ApiError ? 'Could not reach the server.' : needsConnect(e) ? 'The connection has ended. Go back and connect again.' : e.message;
      });
    }
  }

  Future<void> _load() async {
    try {
      final l = await widget.client.fileVersions(widget.account, widget.path);
      if (mounted) setState(() { list = l; loading = false; error = null; });
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _show(FileVersion v) async {
    setState(() { open = v; diff = null; error = done = null; });
    try {
      final d = await widget.client.fileVersionDiff(widget.account, widget.path, v.id);
      if (mounted && open == v) setState(() => diff = d);
    } catch (e) {
      if (mounted && open == v) setState(() => open = null);
      await _failed(e);
    }
  }

  Future<void> _putBack(FileVersion v) async {
    if (busy) return;
    final ok = await widget.guard.safety.authorise('Put back a version of ${nameOf(widget.path)}');
    if (!mounted) return;
    if (!ok.ok) {
      setState(() => error = ok.message ?? 'Not confirmed. Nothing was sent.');
      return;
    }
    setState(() { busy = true; error = done = null; });
    try {
      final text = await widget.client.fileVersionText(widget.account, widget.path, v.id);
      final now = await widget.client.fileRead(widget.account, widget.path);
      if (!mounted) return;
      final r = await saveFileText(context, widget.client, account: widget.account, path: widget.path, text: text, version: now.version);
      if (!mounted) return;
      setState(() {
        busy = false;
        if (r != null) {
          open = null;
          done = 'The version of ${_when(v)} is back. The text it replaced is kept as a version.';
        }
      });
      if (r != null && r.reload.isNotEmpty) await offerReload(context, widget.client, account: widget.account, path: widget.path, service: r.reload);
      await _load();
    } catch (e) {
      await _failed(e);
    }
  }

  String _when(FileVersion v) => formatWhen(DateTime.fromMillisecondsSinceEpoch(v.when * 1000));

  @override
  Widget build(BuildContext context) {
    final c = context.c, l = list, o = open, d = diff;
    return PopScope(
      canPop: o == null,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) setState(() => open = null); },
      child: Scaffold(
        appBar: plainBar(),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          PageHeading(o == null ? 'Earlier versions' : _when(o), subtitle: nameOf(widget.path)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: c.ok)),
          if (o == null && loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (o == null && l != null && l.isEmpty) Panel(child: Text('No versions yet. One is kept each time the file is saved here or on the web panel.', style: TextStyle(color: c.muted))),
          if (o == null && l != null && l.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (final v in l) ListTile(
              leading: Icon(Icons.history_rounded, color: c.brand),
              title: Text(_when(v), style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 14.5)),
              subtitle: Text('${formatBytes(v.size)}${v.system ? ' - kept with sudo' : ''}', style: TextStyle(color: c.muted, fontSize: 12.5)),
              trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
              onTap: () => _show(v),
            ),
          ])),
          if (o != null && d == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (o != null && d != null) ...[
            if (d.same) Notice('The file is the same now.', color: c.muted)
            else ...[
              Text('Since then: ${d.added} added, ${d.removed} removed', style: TextStyle(color: c.muted, fontSize: 13)),
              const SizedBox(height: 10),
              FilledButton.icon(onPressed: busy ? null : () => _putBack(o), icon: const Icon(Icons.restore_rounded), label: Text(busy ? 'Putting it back...' : 'Put this version back')),
              const SizedBox(height: 12),
              DiffView(diff: d),
            ],
          ],
        ]),
      ),
    );
  }
}

class DiffView extends StatelessWidget {
  final FileDiff diff;
  const DiffView({super.key, required this.diff});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (op, text) in diff.lines)
          if (op == '@') const Divider(height: 14)
          else Container(
            color: op == '+' ? Palette.tint(c.ok) : op == '-' ? Palette.tint(c.bad) : null,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
            child: Text('$op $text', style: TextStyle(color: op == '+' ? c.ok : op == '-' ? c.bad : c.ink, fontFamily: 'monospace', fontSize: 12, height: 1.4)),
          ),
      ])),
      if (diff.more) Padding(padding: const EdgeInsets.only(top: 8), child: Text('More changed than is shown here. See the rest on the web panel.', style: TextStyle(color: c.muted, fontSize: 12.5))),
    ]);
  }
}
