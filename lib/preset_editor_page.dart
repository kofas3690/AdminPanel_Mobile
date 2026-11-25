import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'preset_edit.dart';
import 'safety.dart';
import 'ui.dart';

/// Add, change, reorder and delete the command presets of one server (panel 6.24.0). Every change replaces the whole list on the
/// panel, which checks each entry again; the phone only ever saves what the administrator typed here and sees what the panel says.
class PresetEditorPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const PresetEditorPage({super.key, required this.client, required this.serverName, required this.guard, required this.onRevoked});
  @override
  State<PresetEditorPage> createState() => _PresetEditorPageState();
}

class _PresetEditorPageState extends State<PresetEditorPage> {
  List<ManagedPreset> list = const [];
  int skipped = 0, max = maxManaged;
  String? error, note;
  bool loading = true, saving = false, _inflight = false;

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
      final o = await widget.client.managePresets();
      if (!mounted) return;
      setState(() { list = o.presets; skipped = o.skipped; max = o.max; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.status == 403
            ? 'Editing presets from the phone is switched off on this server, or your role cannot do it. An administrator turns it on in the web panel (Command presets).'
            : e.oldPanel ? 'This panel does not support editing presets from the phone. Update the panel to 6.24.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading presets.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  /// Sends [next] as the new list after the usual confirmation. On success the screen shows it; on failure the old list stays.
  Future<bool> _persist(List<ManagedPreset> next, String what, String done) async {
    if (saving) return false;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: '$what on ${widget.serverName}?', action: 'Save', authReason: '$what on ${widget.serverName}',
      needs: (c) => c.presetsEdit,
      impacts: const [
        'Presets are commands the server runs as root when someone taps Run.',
        'The server checks every command again and refuses anything unsafe.',
        'The change takes effect at once and is recorded in the audit log with this phone.',
      ],
    ));
    if (!go || !mounted) return false;
    setState(() { saving = true; note = null; });
    String? msg;
    var ok = false;
    try {
      await widget.client.savePresets(next, newIdempotencyKey());
      ok = true;
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return false; }
      msg = e.status == 0 ? '${e.message} Nothing was changed on the screen; check the list and try again.' : e.message;
    } catch (_) {
      msg = 'Something unexpected went wrong. The presets may or may not have been saved; pull down to reload.';
    }
    if (!mounted) return false;
    setState(() {
      saving = false;
      if (ok) { list = next; note = done; } else { note = msg; }
    });
    return ok;
  }

  Future<void> _edit(int? index) async {
    final result = await showModalBottomSheet<ManagedPreset>(
      context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
      builder: (_) => _PresetForm(existing: index == null ? null : list[index], taken: [for (final p in list) p.id]),
    );
    if (result == null || !mounted) return;
    final next = List<ManagedPreset>.of(list);
    if (index == null) { next.add(result); } else { next[index] = result; }
    await _persist(next, index == null ? 'Add "${result.label}"' : 'Save "${result.label}"', index == null ? 'Preset added.' : 'Preset saved.');
  }

  Future<void> _delete(int i) async {
    final next = List<ManagedPreset>.of(list)..removeAt(i);
    await _persist(next, 'Delete "${list[i].label}"', 'Preset deleted.');
  }

  Future<void> _move(int i, int by) async {
    final j = i + by;
    if (j < 0 || j >= list.length) return;
    final next = List<ManagedPreset>.of(list);
    final p = next.removeAt(i);
    next.insert(j, p);
    await _persist(next, 'Reorder presets', 'Order saved.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
        appBar: plainBar(),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
            const PageHeading('Edit presets', subtitle: 'Administrators only. Saved on the server.'),
            if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: _isDone(note!) ? c.ok : c.bad)),
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
            if (loading && error == null && list.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (error == null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
                  onPressed: saving || loading || list.length >= max ? null : () => _edit(null),
                  icon: const Icon(Icons.add_rounded), label: Text('Add a preset (${list.length} of $max)'),
                )),
              ),
              if (!loading && list.isEmpty) Panel(child: Text('No presets yet. Tap "Add a preset".', style: TextStyle(color: c.muted))),
              for (var i = 0; i < list.length; i++) _card(i),
              if (skipped > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('$skipped entr${skipped == 1 ? 'y' : 'ies'} in the presets file did not pass the server\'s checks and ${skipped == 1 ? 'is' : 'are'} hidden. Saving removes ${skipped == 1 ? 'it' : 'them'} from the file.', style: TextStyle(color: c.warn, fontSize: 12.5))),
              Padding(padding: const EdgeInsets.only(top: 12), child: Text('The command is written with the full path of a program, for example /usr/bin/df -h. It runs exactly as written, with no shell. Shells and interpreters (sh, bash, python, env, sudo and similar) are refused by the server. Pull down to reload.', style: TextStyle(color: c.muted, fontSize: 12.5))),
            ],
          ]),
        ),
    );
  }

  bool _isDone(String s) => s == 'Preset added.' || s == 'Preset saved.' || s == 'Preset deleted.' || s == 'Order saved.';

  Widget _card(int i) {
    final c = context.c;
    final p = list[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(p.label, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5))),
          Pill(p.kind == 'safe' ? 'safe' : 'changes files', p.kind == 'safe' ? c.ok : c.warn),
        ]),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(joinCommandLine(p.argv), style: TextStyle(color: c.muted, fontSize: 12.5, fontFamily: 'monospace'))),
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('up to ${p.timeout} s${p.adminOnly ? ' · admin only' : ''}', style: TextStyle(color: c.muted, fontSize: 12.5))),
        const SizedBox(height: 6),
        Row(children: [
          IconButton(tooltip: 'Move up', onPressed: saving || i == 0 ? null : () => _move(i, -1), icon: const Icon(Icons.arrow_upward_rounded)),
          IconButton(tooltip: 'Move down', onPressed: saving || i == list.length - 1 ? null : () => _move(i, 1), icon: const Icon(Icons.arrow_downward_rounded)),
          const Spacer(),
          TextButton(onPressed: saving ? null : () => _delete(i), child: Text('Delete', style: TextStyle(color: c.bad))),
          const SizedBox(width: 4),
          OutlinedButton(onPressed: saving ? null : () => _edit(i), child: const Text('Edit')),
        ]),
      ])),
    );
  }
}

/// The form for one preset. Returns the finished [ManagedPreset], or nothing when cancelled.
class _PresetForm extends StatefulWidget {
  final ManagedPreset? existing;
  final List<String> taken;
  const _PresetForm({required this.existing, required this.taken});
  @override
  State<_PresetForm> createState() => _PresetFormState();
}

class _PresetFormState extends State<_PresetForm> {
  late final TextEditingController label, command, description, note, timeout;
  late String kind;
  late bool adminOnly;
  String? problem;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    label = TextEditingController(text: p?.label ?? '');
    command = TextEditingController(text: p == null ? '' : joinCommandLine(p.argv));
    description = TextEditingController(text: p?.description ?? '');
    note = TextEditingController(text: p?.note ?? '');
    timeout = TextEditingController(text: '${p?.timeout ?? 10}');
    kind = p?.kind ?? 'safe';
    adminOnly = p?.adminOnly ?? false;
  }

  @override
  void dispose() {
    label.dispose();
    command.dispose();
    description.dispose();
    note.dispose();
    timeout.dispose();
    super.dispose();
  }

  void _done() {
    final why = draftProblem(label: label.text, command: command.text, timeoutText: timeout.text);
    if (why != null) { setState(() => problem = why); return; }
    final parts = splitCommandLine(command.text).parts;
    final t = int.parse(timeout.text.trim());
    final old = widget.existing;
    final result = old == null
        ? ManagedPreset(id: freshId(label.text, widget.taken), label: label.text.trim(), argv: parts, description: description.text.trim(), kind: kind, note: note.text.trim(), timeout: t, adminOnly: adminOnly)
        : old.copyWith(label: label.text.trim(), argv: parts, description: description.text.trim(), kind: kind, note: note.text.trim(), timeout: t, adminOnly: adminOnly);
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final parts = splitCommandLine(command.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.existing == null ? 'New preset' : 'Edit preset', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, controller: label, maxLength: 60, decoration: const InputDecoration(labelText: 'Name (shown in the app)', counterText: '')),
          const SizedBox(height: 10),
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next,
            controller: command, autocorrect: false, enableSuggestions: false, keyboardType: TextInputType.url, onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Command', hintText: '/usr/bin/df -h -x tmpfs'),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(parts.error != null ? 'Command: ${parts.error}.' : parts.parts.isEmpty ? 'Start with the full path of a program.' : 'Runs as ${parts.parts.length} part${parts.parts.length == 1 ? '' : 's'}: ${parts.parts.join('  |  ')}',
                style: TextStyle(color: parts.error != null ? c.bad : c.muted, fontSize: 12, fontFamily: 'monospace')),
          ),
          const SizedBox(height: 10),
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, controller: description, maxLength: 160, decoration: const InputDecoration(labelText: 'Description (optional)', counterText: '')),
          const SizedBox(height: 10),
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, controller: note, maxLength: 80, decoration: const InputDecoration(labelText: 'Note, for example a warning (optional)', counterText: '')),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('Only reads'), selected: kind == 'safe', onSelected: (_) => setState(() => kind = 'safe')),
            ChoiceChip(label: const Text('Changes things'), selected: kind != 'safe', onSelected: (_) => setState(() => kind = 'changes')),
          ]),
          const SizedBox(height: 10),
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, controller: timeout, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Stop after (seconds, 1 to 25)')),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text('Only administrators may run it', style: TextStyle(color: c.ink))),
            Switch(value: adminOnly, onChanged: (v) => setState(() => adminOnly = v)),
          ]),
          if (problem != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(problem!, style: TextStyle(color: c.bad, fontSize: 13))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: _done, child: const Text('Done'))),
          ]),
        ]),
      ),
    );
  }
}
