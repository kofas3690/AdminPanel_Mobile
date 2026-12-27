import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'containers_page.dart';
import 'hub_page.dart';
import 'installed.dart';
import 'installed_view.dart';
import 'safety.dart';
import 'templates.dart';
import 'ui.dart';

/// App templates (panel 6.90.0; app 0.52.0): the web panel's "From a template" on the phone, for administrators on a full
/// phone. The list (search, one kind at a time), and one template filled in for this server: choose its name, its ports
/// and who can reach them, and its variables (a password the app wants is made here, to copy), then Start it, or Make it a
/// stack. Each is followed as a job on the server until it is done.
class TemplatesPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canActContainers;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final bool hub; // 0.76.21 (panel 7.9.105): the app store's Docker Hub tab
  // 0.76.24 (panel 7.9.108): the app store's Installed tab, when given how to open a container's page
  final void Function(BuildContext context, String id)? openContainer;
  final bool updateAll; // 0.76.25 (panel 7.9.109): Update all on the Installed tab
  final TemplateList? initial; // tests
  final InstalledApps? initialInstalled; // tests
  const TemplatesPage({super.key, required this.client, required this.serverName, required this.canActContainers, required this.guard, required this.onRevoked,
      this.hub = false, this.openContainer, this.updateAll = false, this.initial, this.initialInstalled});
  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  TemplateList? list;
  String? error;
  bool loading = true;
  String q = '', kind = '';
  String tab = 'tpl'; // tpl, hub or installed
  bool get onHub => tab != 'tpl';

  @override
  void initState() {
    super.initState();
    list = widget.initial;
    if (list == null) { _load(); } else { loading = false; }
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.templates();
      if (mounted) setState(() { list = x; error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the templates.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _open(TemplateRow t) => Navigator.push(context, MaterialPageRoute(builder: (_) => TemplatePage(
      client: widget.client, serverName: widget.serverName, row: t, canActContainers: widget.canActContainers, guard: widget.guard, onRevoked: widget.onRevoked)));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = list;
    final rows = x?.filter(q, category: kind) ?? const <TemplateRow>[];
    final cats = x?.categories ?? const <String>[];
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          PageHeading(widget.hub ? 'App store' : 'App templates',
              subtitle: x == null || onHub ? widget.serverName : '${widget.serverName} - ${x.templates.length} apps'),
          // 0.76.21: templates (the panel's own and LinuxServer.io) or Docker Hub, as the web's app store
          if (widget.hub) Padding(padding: const EdgeInsets.only(bottom: 12), child: SegmentedButton<String>(
            segments: [
              const ButtonSegment(value: 'tpl', label: Text('Templates'), icon: Icon(Icons.apps_rounded)),
              const ButtonSegment(value: 'hub', label: Text('Docker Hub'), icon: Icon(Icons.cloud_download_rounded)),
              if (widget.openContainer != null) const ButtonSegment(value: 'installed', label: Text('Installed'), icon: Icon(Icons.inventory_2_rounded)),
            ],
            selected: {tab}, showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => tab = v.first),
          )),
          if (tab == 'installed') InstalledView(client: widget.client, onRevoked: widget.onRevoked, initial: widget.initialInstalled,
              logos: widget.initialInstalled == null, openContainer: (id) => widget.openContainer!(context, id),
              guard: widget.updateAll ? widget.guard : null),
          if (tab == 'hub') HubView(client: widget.client, serverName: widget.serverName, canActContainers: widget.canActContainers, guard: widget.guard, onRevoked: widget.onRevoked),
          if (!onHub && error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (!onHub && loading && x == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (!onHub && x != null) ...[
            TextField(
              onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search,
              decoration: const InputDecoration(hintText: 'Search apps', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) => setState(() => q = v),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: cats.contains(kind) ? kind : '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Kind of app'),
              items: [const DropdownMenuItem(value: '', child: Text('All kinds')), for (final k in cats) DropdownMenuItem(value: k, child: Text(k))],
              onChanged: (v) => setState(() => kind = v ?? ''),
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No app matches.', style: TextStyle(color: c.muted)))),
            for (final cat in cats) if (rows.any((r) => r.category == cat)) ...[
              SectionTitle(cat),
              Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
                for (final (i, t) in rows.where((r) => r.category == cat).indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 68),
                  _row(context, t),
                ],
              ])),
            ],
            if (x.lsioCount > 0) Padding(padding: const EdgeInsets.only(top: 14), child: Text(
                '${x.lsioCount} apps come from the LinuxServer.io catalog${x.lsioUpdated.isEmpty ? '' : ' (list of ${x.lsioUpdated.length >= 10 ? x.lsioUpdated.substring(0, 10) : x.lsioUpdated})'}, '
                'with the settings from their instructions. The newest list is downloaded on the web panel (Containers, From a template, Update the list).',
                style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, TemplateRow t) {
    final c = context.c;
    final sub = [
      t.about,
      if (t.isStack) 'A stack: the app and its database',
      if (t.needs.isNotEmpty) 'Needs ${t.needs.join(', ')}${t.canStack ? ': as a stack' : ': not from here'}',
      if (t.inUse.isNotEmpty) 'Already here: ${t.inUse.join(', ')}',
    ].join('\n');
    return Opacity(
      opacity: t.canRun || t.canStack ? 1 : 0.6,
      child: ListTile(
        leading: ContainerLogo(client: widget.client, name: t.icon, color: c.brand),
        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
        subtitle: Text(sub, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
        trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
        onTap: () => _open(t),
      ),
    );
  }
}

class _PortField {
  final TextEditingController host;
  String ip;
  _PortField(int h, this.ip) : host = TextEditingController(text: '$h');
}

/// One template, as a form: what it is, then its name, ports and variables, then Start or Make it a stack.
class TemplatePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final TemplateRow row;
  final bool canActContainers;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const TemplatePage({super.key, required this.client, required this.serverName, required this.row, required this.canActContainers, required this.guard,
      required this.onRevoked});
  @override
  State<TemplatePage> createState() => _TemplatePageState();
}

class _TemplatePageState extends State<TemplatePage> {
  TemplateDetail? d;
  String? error, busy;
  TemplateJob? job;
  final name = TextEditingController();
  final List<_PortField> ports = [];
  final Map<String, TextEditingController> env = {};
  final Map<String, String> _keys = {}; // run|stack -> Idempotency-Key, kept for a retry of the same press
  Timer? _jobTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _jobTimer?.cancel();
    name.dispose();
    for (final p in ports) { p.host.dispose(); }
    for (final e in env.values) { e.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.template(widget.row.id);
      if (!mounted) return;
      setState(() {
        d = x;
        error = null;
        name.text = x.name;
        ports..clear()..addAll([for (final p in x.ports) _PortField(p.host, p.ip)]);
        env.clear();
        for (final e in x.env) { env[e.name] = TextEditingController(text: e.secret ? newAppPassword() : e.value); }
      });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load the template.');
    }
  }

  /// VPN only is offered for a TCP port when Quick VPN is set up.
  List<String> _choices(TemplateDetail x, TemplatePort p) => [for (final ip in listenChoices) if (ip != 'vpn' || (x.vpn && p.proto == 'tcp')) ip];

  /// What is wrong with the form, or null.
  String? _problem({required bool stack}) {
    final n = name.text.trim();
    if (stack ? !stackNameRe.hasMatch(n) : !containerNameRe.hasMatch(n)) {
      return stack ? 'A stack name is small letters, digits, _ and -, starting with a letter or digit.' : 'A name is letters, digits, _ . and -, starting with a letter or digit.';
    }
    if (stack) return null;
    final seen = <String>{};
    for (final (i, p) in ports.indexed) {
      final h = int.tryParse(p.host.text.trim());
      if (h == null || h < 1 || h > 65535) return 'Port ${d!.ports[i].container}: a number from 1 to 65535.';
      if (!seen.add('$h/${d!.ports[i].proto}')) return 'Port $h is used twice.';
      if (p.ip == 'vpn' && d!.ports[i].proto != 'tcp') return 'Only TCP ports can be on the VPN only.';
    }
    for (final e in d!.env) {
      if (e.secret && (env[e.name]?.text ?? '').isEmpty) return '${e.name} needs a password.';
    }
    return null;
  }

  Future<void> _go({required bool stack}) async {
    final x = d;
    if (x == null) return;
    final bad = _problem(stack: stack);
    if (bad != null) { setState(() => error = bad); return; }
    final n = name.text.trim();
    final web = [for (final (i, p) in x.ports.indexed) if (p.web.isNotEmpty) (int.tryParse(ports[i].host.text.trim()) ?? p.host, ports[i].ip)];
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: stack ? 'Make ${x.row.title} a stack called $n?' : 'Start ${x.row.title} as $n?',
      action: stack ? 'Make the stack' : 'Start',
      authReason: '${stack ? 'Deploy the stack' : 'Start the container'} $n on ${widget.serverName}',
      needs: (c) => c.templates,
      impacts: stack ? [
          'The stack file is written as the web panel writes it, checked, saved as the stack $n, then deployed. Its image is downloaded first: this can take minutes.',
          'Passwords it needs are made on the server and kept in its file. Read them in the Stacks editor on the web panel.',
          if (x.vpn && x.ports.any((p) => p.web.isNotEmpty)) 'Its page goes on the Quick VPN when it is deployed.',
        ] : [
          'The image ${x.image} is downloaded first (this can take minutes), then $n starts with these settings.',
          for (final (h, ip) in web) 'Its page: port $h, ${listenWords(ip).toLowerCase()}${ip == '' ? ': anyone who can reach this server can open it' : ''}.',
          if (x.volumes.isNotEmpty) 'Its folders: ${x.volumes.map((v) => v.sourceFor(n)).join(', ')} (made when missing).',
          if (x.env.any((e) => e.secret)) 'Copy its password first: once it runs, only the variable\'s name is shown.',
        ],
    ));
    if (!ok || !mounted) return;
    final what = stack ? 'stack' : 'run';
    setState(() { busy = what; error = null; job = null; });
    final key = _keys[what] ??= newIdempotencyKey();
    try {
      final r = stack
          ? await widget.client.templateStack(x.row.id, n, key)
          : await widget.client.templateRun(x.row.id, n, [for (final p in ports) (int.parse(p.host.text.trim()), p.ip)],
              {for (final e in x.env) e.name: env[e.name]?.text ?? e.value}, key);
      _keys.remove(what);
      _follow(r.job);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove(what); // the server answered: a new press is a new action
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; });
    }
  }

  Future<void> _follow(String id) async {
    _jobTimer?.cancel();
    try {
      final j = await widget.client.templateJob(id);
      if (!mounted) return;
      setState(() => job = j);
      if (j.running) { _jobTimer = Timer(const Duration(seconds: 2), () => _follow(id)); return; }
      setState(() => busy = null);
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) _jobTimer = Timer(const Duration(seconds: 4), () => _follow(id)); // the job goes on on the server; ask again
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = d, t = widget.row, j = job;
    final n = name.text.trim().isEmpty ? 'NAME' : name.text.trim();
    return Scaffold(
      appBar: plainBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
        Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ContainerLogo(client: widget.client, name: t.icon, color: c.brand, size: 52),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.title, style: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(t.about, style: TextStyle(color: c.muted, fontSize: 13)),
            if (x != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(x.image, style: TextStyle(color: c.muted, fontSize: 12))),
            if (x != null && x.docs.isNotEmpty) TextButton(onPressed: () => launchUrl(Uri.parse(x.docs), mode: LaunchMode.externalApplication), child: const Text('Its instructions')),
          ])),
        ])),
        if (t.needs.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(
            '${t.title} needs ${t.needs.join(', ')}. A container from here does not get that, because it gives the container more of this server. '
            '${t.canStack ? 'A stack may ask for it: read its instructions first, then make it a stack.' : 'Stacks refuse it too: set it up on the command line if you trust it.'}',
            color: c.warn)),
        if (t.inUse.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(
            'It runs here already as ${t.inUse.join(', ')}. A second one gets its own name, ports and folders.', color: c.warn)),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
        if (x == null && error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        if (x != null) ...[
          if (x.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(x.note.replaceAll('NAME', n), color: c.muted)),
          SectionTitle(t.isStack ? 'Stack' : 'Container'),
          Panel(child: TextField(
            controller: name, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done,
            autocorrect: false, decoration: InputDecoration(labelText: t.isStack ? 'Stack name' : 'Name', helperText: 'Its folders are under ${t.isStack ? '/srv/adminpanel-stacks' : '/srv/apps'}/$n'),
            onChanged: (_) => setState(() {}),
          )),
          if (!t.isStack && x.ports.isNotEmpty) ...[
            const SectionTitle('Ports'),
            Panel(child: Column(children: [
              for (final (i, p) in x.ports.indexed) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  SizedBox(width: 110, child: TextField(
                    controller: ports[i].host, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'On the server'),
                  )),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('→ ${p.container}/${p.proto}', style: TextStyle(color: c.ink))),
                  Expanded(child: DropdownButtonFormField<String>(
                    initialValue: _choices(x, p).contains(ports[i].ip) ? ports[i].ip : '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Who can reach it'),
                    items: [for (final ip in _choices(x, p)) DropdownMenuItem(value: ip, child: Text(listenWords(ip)))],
                    onChanged: (v) => setState(() => ports[i].ip = v ?? ''),
                  )),
                ]),
                if (p.about.isNotEmpty || p.web.isNotEmpty || p.moved) Padding(padding: const EdgeInsets.only(top: 4), child: Text([
                  if (p.web.isNotEmpty) 'Its page (${p.web})',
                  if (p.about.isNotEmpty) p.about,
                  if (p.moved) 'Its usual number is in use here, so another is suggested',
                ].join('. '), style: TextStyle(color: c.muted, fontSize: 12))),
                if (ports[i].ip == '' && p.web.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(
                    'On all addresses, anyone who can reach this server can open it.', style: TextStyle(color: c.warn, fontSize: 12))),
              ])),
            ])),
          ],
          if (!t.isStack && x.env.isNotEmpty) ...[
            const SectionTitle('Variables'),
            Panel(child: Column(children: [
              for (final e in x.env) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: TextField(
                controller: env[e.name], onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, autocorrect: false,
                decoration: InputDecoration(labelText: e.name, helperText: e.secret ? 'A new random password, made on this phone. Copy it before you start.' : null,
                    suffixIcon: e.secret ? Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded), onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: env[e.name]!.text));
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
                      }),
                      IconButton(tooltip: 'Another one', icon: const Icon(Icons.refresh_rounded), onPressed: () => setState(() => env[e.name]!.text = newAppPassword())),
                    ]) : null),
              )),
            ])),
          ],
          if (!t.isStack && (x.volumes.isNotEmpty || x.shmMb != null)) ...[
            const SectionTitle('Folders'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final v in x.volumes) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(
                  '${v.sourceFor(n)} → ${v.target}${v.readOnly ? ' (read only)' : ''}${v.about.isEmpty ? '' : '\n   ${v.about}'}', style: TextStyle(color: c.ink, fontSize: 13))),
              if (x.shmMb != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Shared memory: ${x.shmMb} MB', style: TextStyle(color: c.muted, fontSize: 12.5))),
            ])),
          ],
          if (x.extras.isNotEmpty) ...[
            const SectionTitle('Also in its instructions'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final e in x.extras) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('• $e', style: TextStyle(color: c.muted, fontSize: 12.5))),
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Not filled in. Add what you need on the web panel.', style: TextStyle(color: c.muted, fontSize: 12))),
            ])),
          ],
          const SizedBox(height: 14),
          if (t.canRun) FilledButton.icon(
              onPressed: busy != null ? null : () => _go(stack: false),
              icon: busy == 'run' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow_rounded),
              label: const Text('Start')),
          if (t.canStack) Padding(padding: const EdgeInsets.only(top: 8), child: t.canRun
              ? OutlinedButton.icon(onPressed: busy != null ? null : () => _go(stack: true),
                  icon: busy == 'stack' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.layers_rounded),
                  label: const Text('Make it a stack instead'))
              : FilledButton.icon(onPressed: busy != null ? null : () => _go(stack: true),
                  icon: busy == 'stack' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.layers_rounded),
                  label: const Text('Make it a stack'))),
          if (t.canStack && t.canRun) Padding(padding: const EdgeInsets.only(top: 6), child: Text(
              'A stack is a Compose file on the server that you can change and deploy again on the web panel. Its ports and variables are the template\'s own.',
              style: TextStyle(color: c.muted, fontSize: 12))),
        ],
        if (j != null) Padding(padding: const EdgeInsets.only(top: 14), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (j.running) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            else Icon(j.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: j.ok ? c.ok : c.bad, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(j.running ? '${j.title}…' : j.ok ? '${j.title}: done.' : '${j.title}: failed.', style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
          ]),
          if (!j.running && !j.ok && j.error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(j.error, style: TextStyle(color: c.bad, fontSize: 12.5))),
          if (j.lines.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(
              (j.lines.length > 12 ? j.lines.sublist(j.lines.length - 12) : j.lines).join('\n'),
              style: TextStyle(color: c.muted, fontFamily: 'monospace', fontSize: 11.5, height: 1.35))),
          if (j.ok && j.container != null) Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton.tonalIcon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContainerPage(client: widget.client, serverName: widget.serverName,
                  id: j.container!, canAct: widget.canActContainers, guard: widget.guard, onRevoked: widget.onRevoked))),
              icon: const Icon(Icons.view_in_ar_rounded), label: const Text('Open the container'))),
          if (j.ok && j.container == null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(
              'It is on the Stacks screen (More, Stacks), with its log.', style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]))),
      ]),
    );
  }
}
