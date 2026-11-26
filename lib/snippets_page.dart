import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'snippets.dart';
import 'ui.dart';

/// Your Terminal snippets (panel 6.54.0): tap one to copy the command. Look and copy only.
class SnippetsPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const SnippetsPage({super.key, required this.client, required this.serverName, required this.onRevoked});
  @override
  State<SnippetsPage> createState() => _SnippetsPageState();
}

class _SnippetsPageState extends State<SnippetsPage> {
  List<Snippet>? list;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await widget.client.snippets();
      if (mounted) setState(() { list = l; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) {
        await widget.onRevoked();
        return;
      }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the snippets.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _copy(Snippet s) async {
    try {
      await Clipboard.setData(ClipboardData(text: s.cmd));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied "${s.name}".')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not copy. Press and hold the command to select it.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final l = list;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading('Snippets', subtitle: widget.serverName),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && l == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (l != null && l.isEmpty)
            Notice('No snippets yet. Save some on the web panel\'s Terminal page: type a command, give it a name, Save the box.', color: c.muted),
          if (l != null && l.isNotEmpty)
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                for (var i = 0; i < l.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  InkWell(
                    onTap: () => _copy(l[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(l[i].cmd, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontFamily: 'monospace', fontSize: 12.5)),
                        ])),
                        const SizedBox(width: 8),
                        Icon(Icons.copy_rounded, size: 20, color: c.muted),
                      ]),
                    ),
                  ),
                ],
              ]),
            ),
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('Tap one to copy the command. Snippets are made and changed on the web panel\'s Terminal page; nothing runs from the phone.', style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
      ),
    );
  }
}
