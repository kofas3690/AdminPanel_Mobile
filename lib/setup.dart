import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'models.dart' show envelopeData;
import 'tips.dart';
import 'ui.dart';

/// "Set up this server" (panel 7.9.66, contract section 49; the web panel's Overview, 7.9.65; app 0.72.0): the few
/// things worth doing on a new server, each done, not done, or unknown (null: it could not be checked, never shown as
/// done), with the app's own screen for it, or the web panel's page.

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

class SetupItem {
  final String id, title, detail, web;
  final bool? done;
  final bool optional;
  final String? screen;
  const SetupItem(this.id, this.title, this.done, this.detail, this.optional, this.screen, this.web);

  static SetupItem? tryParse(Object? v) {
    if (v is! Map) return null;
    final id = _s(v['id'], 20), title = _s(v['title'], 80);
    if (id.isEmpty || title.isEmpty) return null;
    final d = v['done'];
    final sc = v['screen'];
    final web = _s(v['web'], 80);
    return SetupItem(id, title, d is bool ? d : null, _s(v['detail'], 300), v['optional'] == true,
        sc is String && const ['backups', 'updates', 'hangguard', 'uptime', 'vpn'].contains(sc) ? sc : null,
        web.startsWith('/') ? web : '');
  }
}

class SetupList {
  final List<SetupItem> items;
  final int done, total;
  const SetupList(this.items, this.done, this.total);

  static SetupList? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['items'] is! List) return null;
    final items = (d['items'] as List).take(20).map(SetupItem.tryParse).whereType<SetupItem>().toList();
    if (items.isEmpty) return null;
    final need = items.where((i) => !i.optional);
    return SetupList(items, need.where((i) => i.done == true).length, need.length);   // counted here, never trusted blindly
  }

  bool get allDone => total > 0 && done >= total;

  /// Where a not-done item is set up, in words, when the app has no screen for it.
  static String webWords(SetupItem i) {
    const names = {'/alerts.html': 'Alerts', '/firewall.html': 'Firewall', '/autoupdates.html': 'Software updates, Automatic updates',
      '/backups.html': 'Backups', '/hangguard.html': 'Hang guard', '/uptime.html': 'Uptime', '/vpn.html': 'Networking, VPN', '/panel.html#phones': 'Accounts, Panel access'};
    final n = names[i.web];
    return n == null ? 'On the web panel.' : 'On the web panel: $n.';
  }
}

/// The card on the home screen. Shown while tips are on and the list is not hidden; asks the panel once per opening.
class SetupCard extends StatefulWidget {
  final PanelClient client;
  final bool Function(String screen) onOpen; // false when the app cannot open that screen here
  const SetupCard({super.key, required this.client, required this.onOpen});
  @override
  State<SetupCard> createState() => _SetupCardState();
}

class _SetupCardState extends State<SetupCard> {
  SetupList? list;
  bool open = false;
  String? note;

  @override
  void initState() {
    super.initState();
    Tips.instance.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    Tips.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool fresh = false}) async {
    try {
      final l = await widget.client.setup(fresh: fresh);
      if (mounted) setState(() { list = l; open = !l.allDone; });
    } catch (_) {
      // the list is extra: when it cannot be read the home screen shows without it
    }
  }

  void _tap(SetupItem i) {
    if (i.screen != null && widget.onOpen(i.screen!)) {
      Future.delayed(const Duration(seconds: 2), () { if (mounted) _load(fresh: true); });   // ticked when you come back
      return;
    }
    setState(() => note = '${i.title}: ${SetupList.webWords(i)}');
  }

  @override
  Widget build(BuildContext context) {
    final t = Tips.instance;
    final l = list;
    if (l == null || !t.loaded || !t.on || t.setupHidden) return const SizedBox.shrink();
    final c = context.c;
    Widget row(SetupItem i) {
      final mark = i.done == true ? c.ok : i.done == null ? c.muted : c.border;
      return InkWell(
        onTap: i.done == true ? null : () => _tap(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22, height: 22, margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(shape: BoxShape.circle, color: i.done == true ? c.ok : null, border: Border.all(color: mark, width: 2)),
              child: i.done == true ? Icon(Icons.check_rounded, size: 15, color: c.card) : i.done == null ? Center(child: Text('?', style: TextStyle(color: c.muted, fontSize: 12, fontWeight: FontWeight.w700))) : null,
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.title, style: TextStyle(color: i.done == true ? c.muted : c.ink, fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(i.detail, style: TextStyle(color: c.muted, fontSize: 12.5)),
            ])),
            if (i.done != true) Icon(i.screen != null ? Icons.chevron_right_rounded : Icons.open_in_browser_rounded, color: c.muted, size: 20),
          ]),
        ),
      );
    }
    final need = l.items.where((i) => !i.optional).toList(), extra = l.items.where((i) => i.optional).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(l.allDone ? 'This server is set up' : 'Set up this server', style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w700))),
            Text('${l.done} of ${l.total}', style: TextStyle(color: c.muted, fontSize: 12.5)),
            IconButton(
              tooltip: open ? 'Fold' : 'Show the list',
              onPressed: () => setState(() => open = !open),
              icon: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 2, bottom: 4),
            child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: l.total == 0 ? 0 : l.done / l.total, minHeight: 6, color: c.ok, backgroundColor: c.border)),
          ),
          if (open) ...[
            for (final i in need) row(i),
            if (extra.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8, bottom: 2), child: Text('ALSO USEFUL', style: TextStyle(color: c.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.6))),
            for (final i in extra) row(i),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 6, right: 8), child: Notice(note!)),
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => t.setSetupHidden(true), child: const Text('Hide this list'))),
          ],
        ]),
      ),
    );
  }
}
