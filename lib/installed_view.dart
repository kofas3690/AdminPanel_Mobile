import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'containers_page.dart' show ContainerLogo;
import 'installed.dart';
import 'ui.dart';

/// The app store's Installed tab (panel 7.9.108; app 0.76.24): every container as the store shows it, apps first and then
/// each stack's, with its state, Open buttons and an update or newer version. Tapping one opens its container page.
class InstalledView extends StatefulWidget {
  final PanelClient client;
  final void Function(String id) openContainer;
  final Future<void> Function() onRevoked;
  final InstalledApps? initial; // tests
  final bool logos; // tests: no logo downloads
  const InstalledView({super.key, required this.client, required this.openContainer, required this.onRevoked, this.initial, this.logos = true});
  @override
  State<InstalledView> createState() => _InstalledViewState();
}

class _InstalledViewState extends State<InstalledView> {
  InstalledApps? data;
  String? error;
  bool loading = true;
  String q = '', show = '';

  @override
  void initState() {
    super.initState();
    data = widget.initial;
    if (data == null) { _load(); } else { loading = false; }
  }

  Future<void> _load() async {
    if (mounted) setState(() => loading = true);
    try {
      final x = await widget.client.storeInstalled();
      if (mounted) setState(() { data = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load what is installed.');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = data;
    if (x == null) {
      return Column(children: [
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
        if (loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('Try again')),
      ]);
    }
    final rows = x.filter(q, show: show);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
      if (!x.running) Notice(x.error.isEmpty ? 'Docker is not running.' : x.error, color: c.warn)
      else if (x.apps.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(
          'Nothing is installed yet. Find an app in the other tabs.', textAlign: TextAlign.center, style: TextStyle(color: c.muted))))
      else ...[
        TextField(
          onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'Search what is installed', prefixIcon: Icon(Icons.search_rounded)),
          onChanged: (v) => setState(() => q = v),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final (k, w) in [('', 'All ${x.apps.length}'), ('running', 'Running ${x.runningCount}'), ('stopped', 'Stopped ${x.apps.length - x.runningCount}'),
              ('updates', 'With an update ${x.updates}')])
            ChoiceChip(label: Text(w), selected: show == k, showCheckmark: false, onSelected: (_) => setState(() => show = k)),
        ]),
        if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No installed app matches.', style: TextStyle(color: c.muted)))),
        for (final g in x.groups) if (rows.any((a) => a.stack == g)) ...[
          SectionTitle(g.isEmpty ? 'Apps' : 'Stack: $g'),
          Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (final (i, a) in rows.where((a) => a.stack == g).indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 68),
              _row(context, a),
            ],
          ])),
        ],
        Padding(padding: const EdgeInsets.only(top: 14), child: Text(
            'Tap an app for its page: logs, settings, Recreate, Change version and Remove. Newer versions show here once the Containers page has looked for them.',
            style: TextStyle(color: c.muted, fontSize: 12.5))),
      ],
    ]);
  }

  Widget _row(BuildContext context, InstalledApp a) {
    final c = context.c;
    final stateColor = !a.running ? c.muted : a.unhealthy ? c.warn : c.ok;
    return InkWell(
      onTap: () => widget.openContainer(a.id),
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 12, 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        widget.logos ? ContainerLogo(client: widget.client, name: a.icon.isEmpty ? null : a.icon, color: c.brand)
            : IconBadge(Icons.view_in_ar_rounded, c.brand),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
          Text('${a.from} · ${a.name} · ${a.image}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Pill(a.stateWords, stateColor),
            if (a.newest.isNotEmpty) Pill('New version ${a.newest}', c.warn)
            else if (a.update == 'update') Pill('Update available', c.warn),
            for (final l in a.open.take(2))
              ActionChip(label: Text(l.label), visualDensity: VisualDensity.compact,
                  onPressed: () => launchUrl(l.uri(widget.client.host), mode: LaunchMode.externalApplication)),
          ]),
        ])),
        Icon(Icons.chevron_right_rounded, color: c.muted),
      ])),
    );
  }
}
