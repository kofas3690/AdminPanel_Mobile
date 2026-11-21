import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'preset_editor_page.dart';
import 'presets.dart';
import 'safety.dart';
import 'ui.dart';

/// Quick commands an administrator defined on the server. The phone only picks one by name; it can never type a command.
/// Start-up work is one guarded load with a timeout (inside PanelClient) and an error fallback.
class PresetsPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const PresetsPage({super.key, required this.client, required this.serverName, required this.guard, required this.onRevoked});
  @override
  State<PresetsPage> createState() => _PresetsPageState();
}

class _PresetsPageState extends State<PresetsPage> {
  PresetsOverview? ov;
  String? error, note, runningId;
  bool loading = true, canEdit = false, _inflight = false;
  final Map<String, String> _keys = {}; // one key per preset being run, kept while the answer is unknown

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
      final o = await widget.client.presets();
      if (!mounted) return;
      setState(() { ov = o; error = null; loading = false; });
      final cp = await widget.guard.fresh(); // null when the panel could not be asked: then no Edit button
      if (!mounted) return;
      setState(() => canEdit = cp != null && cp.feature('presets_edit') && cp.presetsEdit);
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.oldPanel ? 'This panel does not support presets. Update the panel to 6.11.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading presets.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  Future<void> _openEditor() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PresetEditorPage(client: widget.client, serverName: widget.serverName, guard: widget.guard, onRevoked: widget.onRevoked)));
    if (mounted) await _load();
  }

  Future<void> _run(Preset p) async {
    if (runningId != null) return;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Run "${p.label}" on ${widget.serverName}?', action: 'Run', authReason: 'Run ${p.label} on ${widget.serverName}',
      needs: (c) => c.presetsRun,
      impacts: [
        if (p.description.isNotEmpty) p.description,
        p.safe ? 'It only reads information; it should not change anything.' : 'It can change files or settings on the server.',
        'It stops by itself after ${p.timeout} seconds.',
        'The panel records who ran it. What it prints comes back here.',
      ],
    ));
    if (!go || !mounted) return;
    final key = _keys[p.id] ??= newIdempotencyKey();
    setState(() { runningId = p.id; note = null; });
    PresetResult? res;
    String? msg;
    try {
      res = await widget.client.runPreset(p.id, key);
      _keys.remove(p.id);
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap Run again to retry; it will not run twice.'; // keep the key: same request again
      } else {
        _keys.remove(p.id);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. It may or may not have run; check the audit log before trying again.';
    }
    if (!mounted) return;
    setState(() { runningId = null; note = msg; });
    if (res != null) await _showResult(res);
  }

  Future<void> _showResult(PresetResult r) async {
    final c = context.c;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false, initialChildSize: 0.7, maxChildSize: 0.95,
        builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Row(children: [
            Expanded(child: Text(r.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            Pill(r.ok ? 'Finished' : r.timedOut ? 'Timed out' : 'Failed (${r.code})', r.ok ? c.ok : c.bad),
          ]),
          Padding(padding: const EdgeInsets.only(top: 4, bottom: 12), child: Text('Took ${r.seconds.toStringAsFixed(1)} s', style: TextStyle(color: c.muted, fontSize: 12.5))),
          Container(
            width: double.infinity, padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.border)),
            child: SelectableText(r.output.isEmpty ? '(no output)' : r.output, style: TextStyle(color: c.ink, fontSize: 12.5, fontFamily: 'monospace', height: 1.35)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: r.output.isEmpty ? null : () async {
                await Clipboard.setData(ClipboardData(text: r.output));
                if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Output copied')));
              },
              icon: const Icon(Icons.copy_rounded), label: const Text('Copy output'),
            )),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = ov;
    final c = context.c;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          const PageHeading('Command presets', subtitle: 'Defined on the server. No free text.'),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && o == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (canEdit) Padding(padding: const EdgeInsets.only(bottom: 12), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: _openEditor, icon: const Icon(Icons.edit_rounded), label: const Text('Edit presets')))),
          if (o != null) ...[
            if (o.presets.isEmpty) Panel(child: Text('No presets yet. An administrator adds them in the web panel (Command presets).', style: TextStyle(color: c.muted))),
            for (final p in o.presets) _card(p),
            if (o.skipped > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${o.skipped} entr${o.skipped == 1 ? 'y' : 'ies'} in the presets file did not pass the server\'s checks and ${o.skipped == 1 ? 'is' : 'are'} hidden.', style: TextStyle(color: c.warn, fontSize: 12.5))),
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('Only presets an admin added on the server appear here. Each run is audited, stops after at most ${o.maxSeconds} seconds, and shows at most 4 KB of output. Pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }

  Widget _card(Preset p) {
    final c = context.c;
    final busy = runningId == p.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(p.safe ? Icons.visibility_rounded : Icons.terminal_rounded, p.safe ? c.ok : c.warn, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(p.label, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5))),
          Pill(p.safe ? 'safe' : 'changes files', p.safe ? c.ok : c.warn),
        ]),
        if (p.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p.description, style: TextStyle(color: c.ink, fontSize: 13.5))),
        if (p.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(p.note, style: TextStyle(color: c.muted, fontSize: 12.5))),
        const SizedBox(height: 10),
        Row(children: [
          if (p.adminOnly) Padding(padding: const EdgeInsets.only(right: 8), child: Pill('admin only', c.muted)),
          Text('up to ${p.timeout} s', style: TextStyle(color: c.muted, fontSize: 12.5)),
          const Spacer(),
          FilledButton.icon(
            onPressed: p.canRun && runningId == null ? () => _run(p) : null,
            icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow_rounded),
            label: Text(busy ? 'Running' : p.canRun ? 'Run' : p.adminOnly ? 'Admins only' : 'View only'),
          ),
        ]),
      ])),
    );
  }
}
