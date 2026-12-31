import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'files.dart';
import 'files_bin_page.dart';
import 'files_login.dart';
import 'files_text_page.dart';
import 'files_versions_page.dart';
import 'models.dart' show formatBytes, formatWhen;
import 'safety.dart' show Guard;
import 'ui.dart';

/// The File manager on the phone (panel 7.9.129; app 0.76.26). Connect as a Linux account, look through its folders, open and
/// edit text files, and use the recycle bin. The panel does it all with that account's rights, so a folder it may not open
/// stays closed; sudo is a second step. Deleting for good, moving and permissions are done on the web panel.
class FilesPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Guard guard;
  final FilesLogin login;
  final Future<void> Function() onRevoked;
  const FilesPage({super.key, required this.client, required this.serverName, required this.guard, required this.login, required this.onRevoked});
  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  FileAccount? acc; // null: not connected
  FileList? list;
  String? saved; // the account whose password this phone remembers
  String? error, note;
  bool loading = true, busy = false, showHidden = false;
  final _filter = TextEditingController();
  int _seq = 0; // a slow answer for a folder already left is dropped

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final s = await widget.login.account();
    if (mounted) setState(() => saved = s);
    try {
      final a = await widget.client.fileAccounts();
      if (!mounted) return;
      if (a.isEmpty) {
        setState(() => loading = false);
        return;
      }
      acc = a.first;
      await _open(a.first.home);
    } catch (e) {
      await _failed(e);
    }
  }

  /// Shows what went wrong; a lost connection goes back to the connect form, keeping the folder to return to.
  Future<void> _failed(Object e) async {
    if (e is ApiError && e.unauthorised) {
      await widget.onRevoked();
      return;
    }
    if (!mounted) return;
    setState(() {
      loading = busy = false;
      if (e is ApiError && needsConnect(e)) {
        acc = null;
        error = 'The connection has ended. Connect again.';
      } else {
        error = e is ApiError ? e.message : 'Could not reach the server.';
      }
    });
  }

  Future<void> _open(String path, {String q = ''}) async {
    final a = acc;
    if (a == null) return;
    final n = ++_seq;
    setState(() { loading = true; error = null; });
    try {
      final l = await widget.client.fileList(a.user, path, q: q);
      if (!mounted || n != _seq) return;
      setState(() {
        if (list?.path != l.path) _filter.clear();
        list = l;
        loading = false;
      });
    } catch (e) {
      if (n == _seq) await _failed(e);
    }
  }

  Future<void> _again() => _open(list?.path ?? acc?.home ?? '/');

  Future<void> _connect(String account, String password, bool remember) async {
    setState(() { busy = true; error = note = null; });
    try {
      final a = await widget.client.fileConnect(account, password);
      String? why;
      if (remember) why = await widget.login.remember(a.user, password);
      final s = await widget.login.account();
      if (!mounted) return;
      final back = list?.path;
      setState(() { acc = a; saved = s; busy = false; note = why; });
      await _open(back ?? a.home);
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _connectSaved() async {
    final who = saved;
    if (who == null || busy) return;
    final (pw, why) = await widget.login.password(who, 'Connect to the files of ${widget.serverName} as $who');
    if (!mounted) return;
    if (pw == null) {
      setState(() => error = why);
      return;
    }
    await _connect(who, pw, false);
  }

  Future<void> _forget() async {
    await widget.login.forget();
    if (mounted) setState(() => saved = null);
  }

  Future<void> _sudo() async {
    final a = acc, on = !(list?.sudo ?? false);
    if (a == null || busy) return;
    var pw = '';
    if (on) {
      if (saved == a.user) {
        final (p, why) = await widget.login.password(a.user, 'Use sudo on ${widget.serverName}');
        if (!mounted) return;
        if (p == null) {
          setState(() => error = why);
          return;
        }
        pw = p;
      } else {
        final p = await showAppSheet<String>(context: context, isScrollControlled: true, builder: (_) => _PasswordSheet(account: a.user));
        if (p == null || !mounted) return;
        pw = p;
      }
    }
    setState(() { busy = true; error = null; });
    try {
      await widget.client.fileSudo(a.user, on, password: pw);
      if (mounted) setState(() => busy = false);
      await _again();
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _disconnect() async {
    final a = acc;
    if (a == null) return;
    try {
      await widget.client.fileDisconnect(a.user);
    } catch (e) {
      if (e is ApiError && e.unauthorised) {
        await widget.onRevoked();
        return;
      }
    }
    if (mounted) setState(() { acc = null; list = null; error = note = null; });
  }

  /// One change: the phone's lock when the Safety switch asks for it, then [run], then the folder again.
  Future<void> _change(String reason, Future<void> Function() run) async {
    if (busy) return;
    final ok = await widget.guard.safety.authorise(reason);
    if (!mounted) return;
    if (!ok.ok) {
      setState(() => error = ok.message ?? 'Not confirmed. Nothing was sent.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await run();
      if (mounted) setState(() => busy = false);
      await _again();
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _new(bool folder) async {
    final l = list, a = acc;
    if (l == null || a == null) return;
    final name = await _askName(folder ? 'New folder' : 'New file', '', 'Make it');
    if (name == null || !mounted) return;
    await _change('Make $name', () => widget.client.fileNew(a.user, joinPath(l.path, name), folder, newIdempotencyKey()));
  }

  Future<void> _rename(FileItem i) async {
    final l = list, a = acc;
    if (l == null || a == null) return;
    final name = await _askName('Rename ${i.name}', i.name, 'Rename');
    if (name == null || name == i.name || !mounted) return;
    await _change('Rename ${i.name}', () => widget.client.fileRename(a.user, joinPath(l.path, i.name), name, newIdempotencyKey()));
  }

  Future<String?> _askName(String title, String initial, String action) =>
      showAppSheet<String>(context: context, isScrollControlled: true, builder: (_) => _NameSheet(title: title, initial: initial, action: action));

  Future<void> _delete(FileItem i) async {
    final l = list, a = acc;
    if (l == null || a == null) return;
    BinPut? put;
    await _change('Move ${i.name} to the recycle bin', () async => put = await widget.client.fileBinPut(a.user, [joinPath(l.path, i.name)], newIdempotencyKey()));
    final p = put;
    if (p == null || !mounted) return;
    if (p.failed.isNotEmpty) {
      setState(() => error = p.failed.first);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${i.name} is in the recycle bin.'),
      action: SnackBarAction(label: 'Undo', onPressed: () => _undo(a, p.moved)),
    ));
  }

  Future<void> _undo(FileAccount a, List<BinItem> items) async {
    if (items.isEmpty || !mounted) return;
    try {
      final r = await widget.client.fileBinRestore(a.user, items, false, newIdempotencyKey());
      if (!mounted) return;
      if (r.why.isNotEmpty) setState(() => error = r.why);
      await _again();
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted && acc != null) await _again();
  }

  void _tap(FileItem i) {
    final l = list, a = acc;
    if (l == null || a == null) return;
    final p = joinPath(l.path, i.name);
    if (i.isDir) {
      _open(p);
    } else if (i.type == 'file' || i.isLink) {
      _push(FileTextPage(client: widget.client, account: a.user, path: p, guard: widget.guard, onRevoked: widget.onRevoked));
    } else {
      _menu(i);
    }
  }

  Future<void> _menu(FileItem i) async {
    final l = list, a = acc;
    if (l == null || a == null) return;
    final p = joinPath(l.path, i.name);
    final v = await showAppSheet<String>(context: context, isScrollControlled: true, useSafeArea: true, builder: (ctx) => _ItemSheet(item: i, path: p));
    if (v == null || !mounted) return;
    if (v == 'rename') await _rename(i);
    if (v == 'delete') await _delete(i);
    if (v == 'versions') {
      await _push(FileVersionsPage(client: widget.client, account: a.user, path: p, guard: widget.guard, onRevoked: widget.onRevoked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = acc, l = list;
    final up = a != null && l != null && l.path != '/' && l.path != a.home;
    return PopScope(
      canPop: !up,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && l != null) _open(parentOf(l.path)); },
      child: Scaffold(
        appBar: AppBar(scrolledUnderElevation: 0, actions: [
          if (a != null) IconButton(tooltip: 'Recycle bin', icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _push(FilesBinPage(client: widget.client, account: a.user, guard: widget.guard, onRevoked: widget.onRevoked))),
          if (a != null) PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'file') _new(false);
              if (v == 'folder') _new(true);
              if (v == 'hidden') setState(() => showHidden = !showHidden);
              if (v == 'sudo') _sudo();
              if (v == 'home') _open(a.home);
              if (v == 'out') _disconnect();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'file', child: Text('New file')),
              const PopupMenuItem(value: 'folder', child: Text('New folder')),
              const PopupMenuItem(value: 'home', child: Text('Go to the home folder')),
              PopupMenuItem(value: 'hidden', child: Text(showHidden ? 'Hide hidden files' : 'Show hidden files')),
              PopupMenuItem(value: 'sudo', child: Text((l?.sudo ?? false) ? 'Stop using sudo' : 'Use sudo')),
              const PopupMenuItem(value: 'out', child: Text('Disconnect')),
            ],
          ),
        ]),
        body: RefreshIndicator(
          onRefresh: a == null ? _start : _again,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
            PageHeading('Files', subtitle: a == null ? widget.serverName : '${a.user} on ${widget.serverName}'),
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
            if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: context.c.warn)),
            if (a == null && loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (a == null && !loading) ConnectForm(key: ValueKey(saved), saved: saved, busy: busy, onConnect: _connect, onSaved: _connectSaved, onForget: _forget),
            if (a != null && l == null && loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (a != null && l != null) FolderView(
              list: l, showHidden: showHidden, busy: busy || loading, filter: _filter,
              onFilter: (_) => setState(() {}),
              onSearch: l.more ? (q) => _open(l.path, q: q) : null,
              onOpen: _open, onTap: _tap, onMenu: _menu, onSudoOff: _sudo,
            ),
          ]),
        ),
      ),
    );
  }
}

/// Connect as a Linux account, or with the remembered one after the phone's own lock.
class ConnectForm extends StatefulWidget {
  final String? saved;
  final bool busy;
  final void Function(String account, String password, bool remember) onConnect;
  final VoidCallback onSaved, onForget;
  const ConnectForm({super.key, required this.saved, required this.busy, required this.onConnect, required this.onSaved, required this.onForget});
  @override
  State<ConnectForm> createState() => _ConnectFormState();
}

class _ConnectFormState extends State<ConnectForm> {
  final _user = TextEditingController(), _pw = TextEditingController();
  bool remember = false;
  late bool other = widget.saved == null;

  @override
  void dispose() {
    _user.dispose();
    _pw.dispose();
    super.dispose();
  }

  void _go() {
    final u = _user.text.trim();
    if (u.isEmpty || _pw.text.isEmpty || widget.busy) return;
    final p = _pw.text;
    _pw.clear();
    hideKeyboard();
    widget.onConnect(u, p, remember);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = widget.saved;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (s != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Connect as $s', style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: widget.busy ? null : widget.onSaved, icon: const Icon(Icons.fingerprint_rounded), label: const Text('Use fingerprint or screen lock')),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: TextButton(onPressed: widget.busy ? null : () => setState(() => other = !other), child: const Text('Another account'))),
          Expanded(child: TextButton(onPressed: widget.busy ? null : widget.onForget, child: const Text('Forget password'))),
        ]),
      ])),
      if (s != null && other) const SizedBox(height: 12),
      if (other) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Connect to a Linux account', style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('You see and change what that account may. root can\'t be used: connect as your own account, then use sudo.', style: TextStyle(color: c.muted, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(controller: _user, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, autocorrect: false, enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Linux user name', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: _pw, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, obscureText: true, autocorrect: false, enableSuggestions: false,
            onSubmitted: (_) => _go(), decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder())),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: remember, onChanged: (v) => setState(() => remember = v ?? false),
            title: const Text('Remember it on this phone'),
            subtitle: const Text('Encrypted, and used only after your fingerprint or screen lock. Sudo then needs no typing.')),
        const SizedBox(height: 6),
        FilledButton(onPressed: widget.busy ? null : _go, child: Text(widget.busy ? 'Connecting...' : 'Connect')),
      ])),
    ]);
  }
}

IconData fileIcon(FileItem i) {
  if (i.isDir) return i.isLink ? Icons.folder_special_rounded : Icons.folder_rounded;
  if (i.isLink) return Icons.link_rounded;
  final n = i.name.toLowerCase();
  final x = n.contains('.') ? n.substring(n.lastIndexOf('.') + 1) : '';
  return switch (x) {
    'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'svg' => Icons.image_outlined,
    'zip' || 'gz' || 'xz' || 'bz2' || 'zst' || 'tar' || '7z' || 'deb' || 'rpm' => Icons.inventory_2_outlined,
    'mp4' || 'mkv' || 'mp3' || 'flac' || 'wav' => Icons.movie_outlined,
    _ => i.type == 'file' ? Icons.description_outlined : Icons.settings_input_component_rounded,
  };
}

/// One folder: where it is, a filter, and its rows. Apart from loading, so it can be tested without a server.
class FolderView extends StatelessWidget {
  final FileList list;
  final bool showHidden, busy;
  final TextEditingController filter;
  final void Function(String) onFilter;
  final void Function(String)? onSearch; // a folder with more than the panel sends: ask the panel to filter
  final void Function(String path) onOpen;
  final void Function(FileItem) onTap, onMenu;
  final VoidCallback onSudoOff;
  const FolderView({super.key, required this.list, required this.showHidden, required this.busy, required this.filter, required this.onFilter,
      this.onSearch, required this.onOpen, required this.onTap, required this.onMenu, required this.onSudoOff});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final q = filter.text.trim().toLowerCase();
    final rows = [for (final i in list.items) if ((showHidden || !i.hidden || q.startsWith('.')) && i.name.toLowerCase().contains(q)) i];
    final hidden = showHidden ? 0 : list.items.where((i) => i.hidden).length;
    final parts = crumbsOf(list.path);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (list.sudo) Padding(padding: const EdgeInsets.only(bottom: 10), child: Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(color: Palette.tint(c.bad), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(child: Text('Using sudo: you can change anything on this server.', style: TextStyle(color: c.bad, fontSize: 13, fontWeight: FontWeight.w600))),
          TextButton(onPressed: busy ? null : onSudoOff, child: const Text('Stop')),
        ]),
      )),
      SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: Row(children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 1) Text('/', style: TextStyle(color: c.muted)),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: i == parts.length - 1 ? null : () => onOpen(parts[i].$2),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: Text(parts[i].$1,
                style: TextStyle(color: i == parts.length - 1 ? c.ink : c.brand, fontWeight: FontWeight.w700, fontSize: 14))),
          ),
        ],
      ])),
      const SizedBox(height: 4),
      TextField(controller: filter, onChanged: onFilter, onSubmitted: onSearch == null ? null : (v) => onSearch!(v.trim()), onTapOutside: (_) => hideKeyboard(),
          textInputAction: TextInputAction.search, autocorrect: false, enableSuggestions: false,
          decoration: const InputDecoration(hintText: 'Filter this folder', prefixIcon: Icon(Icons.search_rounded), isDense: true, border: OutlineInputBorder())),
      if (list.more) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
          'Only the first ${list.items.length} are shown. Type part of a name and press search to look through all of them.', style: TextStyle(color: c.warn, fontSize: 12.5))),
      SizedBox(height: 10, child: busy ? const Center(child: LinearProgressIndicator(minHeight: 2)) : null),
      if (rows.isEmpty) Panel(child: SizedBox(width: double.infinity, child: Text(
          q.isNotEmpty ? 'No name here contains "${filter.text.trim()}".' : hidden > 0 ? 'Only hidden files here.' : 'This folder is empty.', style: TextStyle(color: c.muted))))
      else Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
        for (final i in rows) _row(context, i),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Text([
        '${rows.length} ${rows.length == 1 ? 'item' : 'items'}',
        if (hidden > 0) '$hidden hidden',
        if (list.free != null) '${formatBytes(list.free!)} free',
      ].join(' - '), style: TextStyle(color: c.muted, fontSize: 12.5))),
    ]);
  }

  Widget _row(BuildContext context, FileItem i) {
    final c = context.c;
    final sub = [
      if (!i.isDir) formatBytes(i.size),
      if (i.mtime > 0) formatWhen(DateTime.fromMillisecondsSinceEpoch(i.mtime * 1000)),
      if (i.isLink && i.target.isNotEmpty) 'to ${i.target}',
    ].join(' - ');
    return InkWell(
      onTap: busy ? null : () => onTap(i),
      onLongPress: busy ? null : () => onMenu(i),
      child: Padding(padding: const EdgeInsets.fromLTRB(14, 6, 4, 6), child: Row(children: [
        Icon(fileIcon(i), color: i.isDir ? c.brand : c.muted, size: 24),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: i.hidden ? c.muted : c.ink, fontWeight: FontWeight.w600, fontSize: 14.5)),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
        ])),
        IconButton(tooltip: 'More for ${i.name}', icon: Icon(Icons.more_vert_rounded, color: c.muted, size: 20), onPressed: busy ? null : () => onMenu(i)),
      ])),
    );
  }
}

class _ItemSheet extends StatelessWidget {
  final FileItem item;
  final String path;
  const _ItemSheet({required this.item, required this.path});

  @override
  Widget build(BuildContext context) {
    final c = context.c, i = item;
    Widget act(String v, IconData icon, String title, {Color? color}) => ListTile(
        contentPadding: EdgeInsets.zero, leading: Icon(icon, color: color ?? c.ink), title: Text(title, style: TextStyle(color: color ?? c.ink)), onTap: () => Navigator.pop(context, v));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(i.name, style: TextStyle(color: c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        SelectableText(path, style: TextStyle(color: c.muted, fontSize: 12.5, fontFamily: 'monospace')),
        const SizedBox(height: 4),
        Text('${i.mode}  ${i.owner}:${i.group}${i.isDir ? '' : '  ${formatBytes(i.size)}'}', style: TextStyle(color: c.muted, fontSize: 12.5, fontFamily: 'monospace')),
        const SizedBox(height: 6),
        if (i.type == 'file') act('versions', Icons.history_rounded, 'Earlier versions'),
        act('rename', Icons.edit_outlined, 'Rename'),
        act('delete', Icons.delete_outline_rounded, 'Move to the recycle bin', color: c.bad),
      ]),
    );
  }
}

class _NameSheet extends StatefulWidget {
  final String title, initial, action;
  const _NameSheet({required this.title, required this.initial, required this.action});
  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _name = TextEditingController(text: widget.initial);
  String? problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _go() {
    final p = nameProblem(_name.text);
    if (p != null) {
      setState(() => problem = p);
      return;
    }
    Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: TextStyle(color: context.c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: _name, autofocus: true, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, autocorrect: false, enableSuggestions: false,
              onSubmitted: (_) => _go(), decoration: InputDecoration(labelText: 'Name', errorText: problem, border: const OutlineInputBorder())),
          const SizedBox(height: 14),
          FilledButton(onPressed: _go, child: Text(widget.action)),
        ]),
      );
}

class _PasswordSheet extends StatefulWidget {
  final String account;
  const _PasswordSheet({required this.account});
  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _pw = TextEditingController();

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Use sudo', style: TextStyle(color: context.c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('For 30 minutes you can open and change anything on this server. Leave the password empty if sudo asks ${widget.account} for none.',
              style: TextStyle(color: context.c.muted, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(controller: _pw, autofocus: true, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, obscureText: true, autocorrect: false,
              enableSuggestions: false, onSubmitted: (v) => Navigator.pop(context, v),
              decoration: InputDecoration(labelText: 'Password of ${widget.account}', border: const OutlineInputBorder())),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(context, _pw.text), child: const Text('Use sudo')),
        ]),
      );
}
