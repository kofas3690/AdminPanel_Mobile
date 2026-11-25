import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'models.dart' show formatBytes;
import 'restore.dart';
import 'safety.dart';
import 'ui.dart';

/// Look inside one backup copy and restore chosen files, or all of it, into a protected folder on the server (panel 6.31.0).
/// Restoring never touches live files and the phone cannot download what it restored: putting a file back is done on the server's console.
class RestorePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final String copy; // the copy's file name
  final Guard guard;
  final Future<void> Function() onRevoked;
  const RestorePage({super.key, required this.client, required this.serverName, required this.copy, required this.guard, required this.onRevoked});
  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  final _q = TextEditingController();
  RestoreFiles? data;
  String? error, note;
  bool loading = true, busy = false, _inflight = false;
  final Set<String> picked = {};
  String? _key; // kept until the panel gave a definite answer, so a retry never restores twice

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

  Future<void> _load() async {
    if (_inflight) return;
    _inflight = true;
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final d = await widget.client.backupFiles(widget.copy, q: _q.text.trim());
      if (!mounted) return;
      setState(() { data = d; loading = false; picked.removeWhere((p) => !d.files.any((f) => f.name == p)); });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        error = e.status == 403
            ? 'Restoring from the phone is switched off on this server, or your role cannot do it. An administrator turns it on in the web panel (Backups).'
            : e.oldPanel ? 'This panel does not support restoring from the phone. Update the panel to 6.31.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while reading the copy.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  Future<void> _restore(List<String> paths) async {
    if (busy) return;
    final all = paths.isEmpty;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: all ? 'Restore the whole copy on ${widget.serverName}?' : 'Restore ${paths.length} ${paths.length == 1 ? 'item' : 'items'} on ${widget.serverName}?',
      action: 'Restore', authReason: 'Restore a backup on ${widget.serverName}',
      needs: (c) => c.restore,
      impacts: [
        'Copies from ${copyLabel(widget.copy)} into a protected folder on the server. Your live files are not touched.',
        'It needs free space on the server, and up to three restored folders can exist at once.',
        'This phone cannot download the files. To put one back, use the server\'s console.',
        'It is recorded in the audit log with this phone.',
      ],
    ));
    if (!go || !mounted) return;
    setState(() { busy = true; note = null; });
    _key ??= newIdempotencyKey();
    String? msg;
    try {
      final r = await widget.client.restoreBackup(widget.copy, paths, _key!);
      _key = null;
      msg = 'Restored ${r.restored} ${r.restored == 1 ? 'item' : 'items'}${r.skipped > 0 ? ' (${r.skipped} skipped)' : ''} into the restored folder ${r.folder}.';
      picked.clear();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status != 0) _key = null; // a definite answer: a new tap is a new request
      msg = e.status == 0 ? '${e.message} The restore may still be running; look at Restored folders before trying again.' : e.message;
    } catch (_) {
      msg = 'Something unexpected went wrong. Look at Restored folders to see whether it happened.';
    }
    if (!mounted) return;
    setState(() { busy = false; note = msg; });
  }

  void _openFolders() => Navigator.push(context, MaterialPageRoute(builder: (_) => RestoredFoldersPage(
      client: widget.client, serverName: widget.serverName, guard: widget.guard, onRevoked: widget.onRevoked)));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = data;
    return Scaffold(
      appBar: AppBar(title: Text('Restore - ${widget.serverName}', overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
          Text('Copy from ${copyLabel(widget.copy)}', style: TextStyle(color: c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Restoring copies files into a protected folder on the server. It never changes your live files.', style: TextStyle(color: c.muted, fontSize: 13)),
          const SizedBox(height: 12),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: c.brand)),
          Row(children: [
            Expanded(child: TextField(onTapOutside: (_) => hideKeyboard(),
              controller: _q, textInputAction: TextInputAction.search, onSubmitted: (_) => _load(),
              decoration: const InputDecoration(hintText: 'Search names', prefixIcon: Icon(Icons.search_rounded), isDense: true),
            )),
            const SizedBox(width: 8),
            IconButton.filledTonal(onPressed: loading ? null : _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'Search'),
          ]),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: busy || loading || error != null ? null : () => _restore(const []),
            icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.settings_backup_restore_rounded),
            label: const Text('Restore everything'),
          )),
          if (picked.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton.tonalIcon(
              onPressed: busy ? null : () => _restore(picked.toList()),
              icon: const Icon(Icons.done_all_rounded),
              label: Text('Restore ${picked.length} selected'),
            )),
          ],
          TextButton.icon(onPressed: _openFolders, icon: const Icon(Icons.folder_special_outlined), label: const Text('Restored folders')),
          if (d == null && loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (d != null) ...[
            SectionTitle(d.matched == d.total ? '${d.total} items' : '${d.matched} of ${d.total} items'),
            if (d.files.isEmpty)
              Panel(child: Text('Nothing matches.', style: TextStyle(color: c.muted)))
            else
              Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
                for (var i = 0; i < d.files.length; i++) CheckboxListTile(
                  key: ValueKey('file-$i'),
                  dense: true, controlAffinity: ListTileControlAffinity.leading,
                  value: picked.contains(d.files[i].name),
                  onChanged: busy ? null : (v) => setState(() { if (v == true) { picked.add(d.files[i].name); } else { picked.remove(d.files[i].name); } }),
                  title: Text(d.files[i].name, style: TextStyle(color: c.ink, fontSize: 13, fontFamily: 'monospace'), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(d.files[i].isDir ? 'Folder (everything inside)' : formatBytes(d.files[i].size), style: TextStyle(color: c.muted, fontSize: 12)),
                ),
              ])),
            if (d.truncated) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Only the first ${d.files.length} matches are shown. Type more of the name to narrow it down.', style: TextStyle(color: c.muted, fontSize: 13))),
          ],
        ]),
      ),
    );
  }
}

/// The restored folders on the server (at most 3 exist). Deleting one frees its space.
class RestoredFoldersPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const RestoredFoldersPage({super.key, required this.client, required this.serverName, required this.guard, required this.onRevoked});
  @override
  State<RestoredFoldersPage> createState() => _RestoredFoldersPageState();
}

class _RestoredFoldersPageState extends State<RestoredFoldersPage> {
  RestoredFolders? data;
  String? error, note;
  bool loading = true, _inflight = false;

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
      final d = await widget.client.restoredFolders();
      if (!mounted) return;
      setState(() { data = d; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() { error = e.status == 403 ? 'Restoring from the phone is switched off on this server, or your role cannot do it.' : e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  Future<void> _delete(RestoredFolder f) async {
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Delete the restored folder on ${widget.serverName}?', action: 'Delete', destructive: true,
      authReason: 'Delete a restored folder on ${widget.serverName}', needs: (c) => c.restore,
      impacts: [
        'Deletes everything restored from ${copyLabel(f.name)} (${f.files} files, ${formatBytes(f.size)}).',
        'The backup copy itself is not touched, and you can restore from it again.',
        'It is recorded in the audit log with this phone.',
      ],
    ));
    if (!go || !mounted) return;
    String? msg;
    try {
      await widget.client.deleteRestored(f.name, newIdempotencyKey());
      msg = 'Deleted.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      msg = e.message;
    } catch (_) {
      msg = 'Something unexpected went wrong.';
    }
    if (!mounted) return;
    setState(() => note = msg);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = data;
    return Scaffold(
      appBar: AppBar(title: Text('Restored folders - ${widget.serverName}', overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
          Text('What a restore copied out of a backup. Only root can open these folders on the server; to put a file back, use the server\'s console (see the Backups page of the web panel).', style: TextStyle(color: c.muted, fontSize: 13)),
          const SizedBox(height: 12),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: c.brand)),
          if (d == null && loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (d != null && d.items.isEmpty) Panel(child: Text('Nothing restored.', style: TextStyle(color: c.muted))),
          if (d != null) for (final f in d.items) Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('From ${copyLabel(f.name)}', style: TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
              Text('${f.files} files, ${formatBytes(f.size)}', style: TextStyle(color: c.muted, fontSize: 13)),
            ])),
            IconButton(onPressed: () => _delete(f), icon: Icon(Icons.delete_outline_rounded, color: c.bad), tooltip: 'Delete'),
          ]))),
        ]),
      ),
    );
  }
}
