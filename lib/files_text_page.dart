import 'dart:convert' show utf8;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'files.dart';
import 'files_versions_page.dart';
import 'models.dart' show formatBytes;
import 'safety.dart' show Guard;
import 'ui.dart';

/// Saves [text] and deals with what the panel says: a check that stopped it (with Save anyway, when that is allowed) and a
/// service to reload. Returns the answer when it was saved, null when it was not. Throws ApiError as the client does.
Future<FileSaved?> saveFileText(BuildContext context, PanelClient client, {required String account, required String path, required String text,
    required String version}) async {
  var r = await client.fileWrite(account, path, text, version);
  if (!r.saved) {
    if (!context.mounted) return null;
    final anyway = await showAppSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => CheckSheet(result: r));
    if (anyway != true) return null;
    r = await client.fileWrite(account, path, text, r.version.isEmpty ? version : r.version, force: true);
    if (!r.saved) return null;
  }
  return r;
}

/// A service whose settings were saved: reload it now?
Future<void> offerReload(BuildContext context, PanelClient client, {required String account, required String path, required String service}) async {
  final go = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
    title: Text('Reload $service?'),
    content: Text('The file is saved and passed its check. $service uses it after a reload.'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reload')),
    ],
  ));
  if (go != true) return;
  final r = await client.fileReload(account, path);
  if (!context.mounted) return;
  await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
    title: Text(r.ok ? 'Reloaded' : 'Not reloaded'),
    content: SingleChildScrollView(child: Text(r.ok || r.log.isEmpty ? r.message : '${r.message}\n\n${r.log}')),
    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
  ));
}

/// Why a check stopped a save.
class CheckSheet extends StatelessWidget {
  final FileSaved result;
  const CheckSheet({super.key, required this.result});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Not saved', style: TextStyle(color: c.ink, fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(result.message, style: TextStyle(color: c.ink, fontSize: 14)),
        if (result.output.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Panel(
            child: SelectableText(result.output, style: TextStyle(color: c.ink, fontFamily: 'monospace', fontSize: 12)))),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back to the text')),
        if (result.force) TextButton(onPressed: () => Navigator.pop(context, true), child: Text('Save anyway', style: TextStyle(color: c.bad))),
      ]),
    );
  }
}

/// One file: its text, line by line, and an editor for it. A file over the editor's size shows its end; anything that is not
/// text says so.
class FileTextPage extends StatefulWidget {
  final PanelClient client;
  final String account, path;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const FileTextPage({super.key, required this.client, required this.account, required this.path, required this.guard, required this.onRevoked});
  @override
  State<FileTextPage> createState() => _FileTextPageState();
}

class _FileTextPageState extends State<FileTextPage> {
  FileText? file;
  FileTail? tail;
  String? error, note;
  bool loading = true, editing = false, saving = false;
  final _edit = TextEditingController();

  bool get _dirty => editing && file != null && _edit.text != file!.text;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _edit.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final f = await widget.client.fileRead(widget.account, widget.path);
      if (mounted) setState(() { file = f; tail = null; loading = false; });
    } on ApiError catch (e) {
      if (e.status == 413) {
        await _loadTail();
        return;
      }
      await _failed(e);
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _loadTail() async {
    try {
      final t = await widget.client.fileTail(widget.account, widget.path);
      if (mounted) setState(() { tail = t; file = null; loading = false; });
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _failed(Object e) async {
    if (e is ApiError && e.unauthorised) {
      await widget.onRevoked();
      return;
    }
    if (!mounted) return;
    setState(() {
      loading = saving = false;
      error = e is! ApiError ? 'Could not reach the server.'
          : needsConnect(e) ? 'The connection has ended. ${_dirty ? 'Copy your text if you need it, then go' : 'Go'} back and connect again.'
          : e.status == 415 ? 'This is not a text file, so it can\'t be shown here.'
          : e.message;
    });
  }

  Future<void> _save() async {
    final f = file;
    if (f == null || saving) return;
    if (utf8.encode(_edit.text).length > 256 * 1024) {
      setState(() => error = 'The text is larger than 256 KB, so it can\'t be saved here.');
      return;
    }
    hideKeyboard();
    final ok = await widget.guard.safety.authorise('Save ${nameOf(widget.path)}');
    if (!mounted) return;
    if (!ok.ok) {
      setState(() => error = ok.message ?? 'Not confirmed. Nothing was sent.');
      return;
    }
    final text = _edit.text;
    setState(() { saving = true; error = note = null; });
    try {
      final r = await saveFileText(context, widget.client, account: widget.account, path: widget.path, text: text, version: f.version);
      if (!mounted) return;
      if (r == null) {
        setState(() => saving = false);
        return;
      }
      setState(() {
        saving = editing = false;
        file = FileText(text, r.version, check: f.check);
        note = r.note.isEmpty ? null : r.note;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.kept ? 'Saved. The old version is kept.' : 'Saved.')));
      if (r.reload.isNotEmpty) await offerReload(context, widget.client, account: widget.account, path: widget.path, service: r.reload);
    } catch (e) {
      await _failed(e);
    }
  }

  Future<bool> _drop() async {
    if (!_dirty) return true;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Drop your changes?'),
      content: const Text('They have not been saved.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Drop them')),
      ],
    ));
    return ok == true;
  }

  Future<void> _stopEditing() async {
    if (await _drop() && mounted) setState(() => editing = false);
  }

  Future<void> _copy() async {
    final t = editing ? _edit.text : file?.text ?? tail?.text ?? '';
    await Clipboard.setData(ClipboardData(text: t));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, f = file, t = tail;
    final canEdit = f != null && f.text.length <= maxPhoneEdit;
    return PopScope(
      canPop: !editing && !saving,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && !saving) _stopEditing(); },
      child: Scaffold(
        appBar: AppBar(scrolledUnderElevation: 0, title: Text(nameOf(widget.path), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), actions: [
          if (!editing && (f != null || t != null)) IconButton(tooltip: 'Copy all', icon: const Icon(Icons.copy_rounded), onPressed: _copy),
          if (!editing && f != null) IconButton(tooltip: 'Earlier versions', icon: const Icon(Icons.history_rounded), onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => FileVersionsPage(client: widget.client, account: widget.account, path: widget.path,
                guard: widget.guard, onRevoked: widget.onRevoked)));
            if (mounted) await _load();
          }),
          if (!editing && t != null) IconButton(tooltip: 'Look again', icon: const Icon(Icons.refresh_rounded), onPressed: _loadTail),
          if (!editing && canEdit) TextButton(onPressed: () => setState(() { _edit.text = f.text; editing = true; note = null; }), child: const Text('Edit')),
          if (editing) TextButton(onPressed: saving ? null : _save, child: Text(saving ? 'Saving...' : 'Save')),
        ]),
        body: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Notice(error!)),
          if (note != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Notice(note!, color: c.warn)),
          if (t != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Notice(
              'This file is ${formatBytes(t.size)}, too large to edit here. ${t.from > 0 ? 'Below is its end.' : ''}', color: c.muted)),
          if (f != null && !canEdit) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Notice('Files over ${formatBytes(maxPhoneEdit)} are edited on the web panel.', color: c.muted)),
          if (editing && (f?.check ?? '').isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Notice('${f!.check} checks this file when you save it.', color: c.muted)),
          Expanded(child: loading ? const Center(child: CircularProgressIndicator())
              : editing ? Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: TextField(
                  // the one field in the app where Enter adds a line, so a tap outside does not close the keyboard while scrolling
                  controller: _edit, expands: true, maxLines: null, onTapOutside: (_) {}, textInputAction: TextInputAction.newline, keyboardType: TextInputType.multiline,
                  autocorrect: false, enableSuggestions: false, smartDashesType: SmartDashesType.disabled, smartQuotesType: SmartQuotesType.disabled,
                  textAlignVertical: TextAlignVertical.top, style: TextStyle(color: c.ink, fontFamily: 'monospace', fontSize: 13, height: 1.4),
                  decoration: const InputDecoration(border: InputBorder.none),
                ))
              : f != null || t != null ? TextLines(text: f?.text ?? t!.text, atEnd: t != null)
              : const SizedBox.shrink()),
        ])),
      ),
    );
  }
}

/// Text line by line, so a long file scrolls smoothly. Long lines wrap.
class TextLines extends StatefulWidget {
  final String text;
  final bool atEnd; // open at the end (the end of a log)
  const TextLines({super.key, required this.text, this.atEnd = false});
  @override
  State<TextLines> createState() => _TextLinesState();
}

class _TextLinesState extends State<TextLines> {
  late List<String> lines = _split();

  List<String> _split() {
    final l = widget.text.split('\n');
    if (l.isNotEmpty && l.last.isEmpty) l.removeLast();
    return widget.atEnd ? l.reversed.toList() : l;
  }

  @override
  void didUpdateWidget(TextLines old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.atEnd != widget.atEnd) lines = _split();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (lines.isEmpty) return Center(child: Text('This file is empty.', style: TextStyle(color: c.muted)));
    final w = 9.0 * '${lines.length}'.length + 6;
    return SelectionArea(child: ListView.builder(
      reverse: widget.atEnd, padding: const EdgeInsets.fromLTRB(12, 0, 16, 24), itemCount: lines.length,
      itemBuilder: (context, i) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!widget.atEnd) SelectionContainer.disabled(child: SizedBox(width: w, child: Text('${i + 1}', textAlign: TextAlign.right, style: TextStyle(color: c.muted, fontFamily: 'monospace', fontSize: 11, height: 1.6)))),
        if (!widget.atEnd) const SizedBox(width: 10),
        Expanded(child: Text(lines[i].isEmpty ? ' ' : lines[i], style: TextStyle(color: c.ink, fontFamily: 'monospace', fontSize: 12.5, height: 1.4))),
      ]),
    ));
  }
}
