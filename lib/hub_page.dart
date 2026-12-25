import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'containers_page.dart';
import 'hub.dart';
import 'safety.dart';
import 'templates.dart';
import 'ui.dart';

/// The app store's Docker Hub tab (panel 7.9.105; app 0.76.21), as on the web (7.9.102, 7.9.103): before a search the most
/// pulled images of Docker and well-known publishers (Most pulled, Docker Official Images, Other publishers, with a
/// category or a publisher); a search over all of Docker Hub. Get opens an image: its versions, then the download and a
/// short start form filled from what the image declares.
class HubView extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final bool canActContainers;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final HubBrowse? initial; // tests
  const HubView({super.key, required this.client, required this.serverName, required this.canActContainers, required this.guard, required this.onRevoked, this.initial});
  @override
  State<HubView> createState() => _HubViewState();
}

const hubSections = {'': 'Most pulled', 'official': 'Official', 'others': 'Other publishers'};

class _HubViewState extends State<HubView> {
  HubBrowse? browse;
  HubSearch? found;
  String? error;
  bool loading = false;
  String section = '', category = '', publisher = '', q = '';
  int shown = 30;
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    browse = widget.initial;
    if (browse == null) _browse();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _fail(Object e, String what) async {
    if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
    if (mounted) setState(() => error = e is ApiError ? e.message : what);
  }

  Future<void> _browse() async {
    setState(() { loading = true; error = null; });
    try {
      final b = await widget.client.hubBrowse();
      if (mounted) setState(() => browse = b);
    } catch (e) {
      await _fail(e, 'Could not reach Docker Hub.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _search({bool more = false}) async {
    final t = search.text.trim();
    if (t.isEmpty) { setState(() { q = ''; found = null; }); return; }
    setState(() { loading = true; error = null; if (!more) { q = t; found = null; } });
    try {
      final r = await widget.client.hubSearch(t, page: more ? (found?.page ?? 1) + 1 : 1);
      if (!mounted) return;
      setState(() {
        final old = more ? found?.results ?? const <HubItem>[] : const <HubItem>[];
        found = HubSearch(results: [...old, ...r.results.where((x) => !old.any((o) => o.name == x.name))], count: r.count, page: r.page, more: r.more);
      });
    } catch (e) {
      await _fail(e, 'Could not search Docker Hub.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _open(HubItem x) => Navigator.push(context, MaterialPageRoute(builder: (_) => HubImagePage(client: widget.client, serverName: widget.serverName,
      item: x, canActContainers: widget.canActContainers, guard: widget.guard, onRevoked: widget.onRevoked)));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final b = browse, f = found;
    final list = q.isNotEmpty
        ? (f?.results ?? const <HubItem>[])
        : (b?.pick(official: section == '' ? null : section == 'official', category: category, publisher: publisher) ?? const <HubItem>[]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: search, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.search, autocorrect: false,
        decoration: InputDecoration(hintText: 'Search Docker Hub', prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: q.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded), onPressed: () { search.clear(); _search(); })),
        onSubmitted: (_) => _search(),
      ),
      const SizedBox(height: 10),
      if (q.isEmpty && b != null) ...[
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final e in hubSections.entries) ChoiceChip(label: Text(e.value), selected: section == e.key,
              onSelected: (_) => setState(() { section = e.key; shown = 30; })),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(
            initialValue: b.categories.any((x) => x.$1 == category) ? category : '', isExpanded: true,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [const DropdownMenuItem(value: '', child: Text('All')), for (final (k, n) in b.categories) DropdownMenuItem(value: k, child: Text('$k ($n)', overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() { category = v ?? ''; shown = 30; }),
          )),
          const SizedBox(width: 8),
          Expanded(child: DropdownButtonFormField<String>(
            initialValue: b.publishers.any((x) => x.$1 == publisher) ? publisher : '', isExpanded: true,
            decoration: const InputDecoration(labelText: 'Publisher'),
            items: [const DropdownMenuItem(value: '', child: Text('All')), for (final (k, n) in b.publishers) DropdownMenuItem(value: k, child: Text('$k ($n)', overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() { publisher = v ?? ''; shown = 30; }),
          )),
        ]),
      ],
      if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Notice(error!)),
      if (loading && list.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
      if (!loading || list.isNotEmpty) ...[
        SectionTitle(q.isNotEmpty ? 'Results for "$q"' : category.isNotEmpty ? category : publisher.isNotEmpty ? (publisher == 'Docker' ? 'Docker Official Images' : 'By $publisher')
            : section == 'official' ? 'Docker Official Images' : section == 'others' ? 'Popular apps from other publishers' : 'Most pulled images'),
        if (list.isEmpty && (b != null || q.isNotEmpty)) Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(
            q.isNotEmpty ? 'Docker Hub has no image matching that.' : 'None here. Search above for any image.', style: TextStyle(color: c.muted)))),
        if (list.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
          for (final (i, x) in list.take(q.isNotEmpty ? list.length : shown).indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 68),
            _row(context, x),
          ],
        ])),
        if (q.isEmpty && list.length > shown) TextButton(onPressed: () => setState(() => shown += 30), child: Text('Show more (${list.length - shown} left)')),
        if (q.isNotEmpty && (f?.more ?? false)) TextButton(onPressed: loading ? null : () => _search(more: true), child: const Text('More results')),
        Padding(padding: const EdgeInsets.only(top: 10), child: Text(
            q.isNotEmpty ? 'Other publishers\' images say who made them. Check who that is before you run one.'
                : 'The most pulled images of Docker and ${(b?.publishers.length ?? 1) - 1} well-known publishers. Search for any other image on Docker Hub.'
                    '${(b?.missing ?? 0) > 0 ? ' (${b!.missing} of them did not answer just now.)' : ''}',
            style: TextStyle(color: c.muted, fontSize: 12.5))),
      ],
    ]);
  }

  Widget _row(BuildContext context, HubItem x) {
    final c = context.c;
    final stats = ['★ ${hubCount(x.stars)}', '⤓ ${hubCount(x.pulls)}', if (x.updated.isNotEmpty) hubAgo(x.updated)].join('  ·  ');
    return ListTile(
      leading: ContainerLogo(client: widget.client, name: x.icon, color: c.brand),
      title: Text(x.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(x.by, style: TextStyle(color: x.official ? c.ok : c.muted, fontSize: 12.5, fontWeight: x.official ? FontWeight.w600 : FontWeight.w400)),
        if (x.description.isNotEmpty) Text(x.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
        Text(stats, style: TextStyle(color: c.muted, fontSize: 11.5)),
      ]),
      isThreeLine: true,
      trailing: FilledButton.tonal(onPressed: () => _open(x), style: FilledButton.styleFrom(visualDensity: VisualDensity.compact), child: const Text('Get')),
      onTap: () => _open(x),
    );
  }
}

/// An image's page: who made it, its numbers, and its versions; Get one opens the start form.
class HubImagePage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final HubItem item;
  final bool canActContainers;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final HubTags? initial; // tests
  const HubImagePage({super.key, required this.client, required this.serverName, required this.item, required this.canActContainers, required this.guard,
      required this.onRevoked, this.initial});
  @override
  State<HubImagePage> createState() => _HubImagePageState();
}

class _HubImagePageState extends State<HubImagePage> {
  HubTags? tags;
  String? error;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    tags = widget.initial;
    if (tags == null) _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() { loading = true; error = null; });
    try {
      final t = await widget.client.hubTags(widget.item.name, page: more ? (tags?.page ?? 1) + 1 : 1);
      if (!mounted) return;
      setState(() => tags = more && tags != null
          ? HubTags(repo: t.repo, arch: t.arch, page: t.page, more: t.more, tags: [...tags!.tags, ...t.tags.where((x) => !tags!.tags.any((o) => o.name == x.name))])
          : t);
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not load its versions.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _get(HubTag t) => Navigator.push(context, MaterialPageRoute(builder: (_) => HubRunPage(client: widget.client, serverName: widget.serverName,
      item: widget.item, tag: t, canActContainers: widget.canActContainers, guard: widget.guard, onRevoked: widget.onRevoked)));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = widget.item, t = tags, best = t?.best;
    Widget stat(String v, String l) => Expanded(child: Column(children: [
      Text(v, style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w800)),
      Text(l, style: TextStyle(color: c.muted, fontSize: 11)),
    ]));
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ContainerLogo(client: widget.client, name: x.icon, color: c.brand, size: 60),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.name, style: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(x.by, style: TextStyle(color: x.official ? c.ok : c.muted, fontSize: 13, fontWeight: FontWeight.w600)),
              ])),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              stat('★ ${hubCount(x.stars)}', 'Stars'), stat(hubCount(x.pulls), 'Downloads'),
              stat(t == null || t.arch.isEmpty ? '…' : t.arch, 'This server'), stat(t == null ? '…' : '${t.tags.length}${t.more ? '+' : ''}', 'Versions'),
            ]),
            if (x.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(x.description, style: TextStyle(color: c.ink, fontSize: 13.5))),
            if (x.page.isNotEmpty) Align(alignment: Alignment.centerLeft, child: TextButton(
                onPressed: () => launchUrl(Uri.parse(x.page), mode: LaunchMode.externalApplication), child: const Text('Its page on Docker Hub'))),
            if (best != null) Padding(padding: const EdgeInsets.only(top: 6), child: SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: () => _get(best), icon: const Icon(Icons.download_rounded), label: Text('Get ${best.name}')))),
          ])),
          if (!x.official) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(
              'Not an official image: it was made by ${x.publisher}. Read its page and check who that is before you run it.', color: c.warn)),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
          const SectionTitle('Versions'),
          if (t == null && loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (t != null && t.tags.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text('It has no versions to download.', style: TextStyle(color: c.muted))),
          if (t != null && t.tags.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (final (i, g) in t.tags.indexed) ...[
              if (i > 0) const Divider(height: 1),
              Opacity(opacity: g.here ? 1 : 0.55, child: ListTile(
                title: Text(g.name, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 14.5)),
                subtitle: Text([
                  [if (g.updated.isNotEmpty) g.updated.length >= 10 ? g.updated.substring(0, 10) : g.updated, if (g.size > 0) hubSize(g.size)].join('  ·  '),
                  g.here ? (g.archs.isEmpty ? 'Built for: not said' : 'Built for: ${g.archs.join(', ')}') : 'Not built for this server (${t.arch}): it would not run here',
                ].where((s) => s.isNotEmpty).join('\n'), style: TextStyle(color: g.here ? c.muted : c.warn, fontSize: 12.5)),
                trailing: g.here ? FilledButton.tonal(onPressed: () => _get(g), style: FilledButton.styleFrom(visualDensity: VisualDensity.compact), child: const Text('Get')) : null,
                onTap: g.here ? () => _get(g) : null,
              )),
            ],
          ])),
          if (t != null && t.more) TextButton(onPressed: loading ? null : () => _load(more: true), child: const Text('More versions')),
          if (t != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Newest first.', style: TextStyle(color: c.muted, fontSize: 12))),
        ]),
      ),
    );
  }
}

class _Port {
  final HubPort p;
  final TextEditingController host;
  String ip = '';
  _Port(this.p) : host = TextEditingController(text: '${p.container}');
}

class _Env {
  final TextEditingController name = TextEditingController(), value = TextEditingController();
}

/// Download one version, read what it declares, and start it: the name, the ports and who can reach them, the folders to
/// keep under /srv/apps/NAME, and any variables. Both steps are followed as jobs on the server.
class HubRunPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final HubItem item;
  final HubTag tag;
  final bool canActContainers;
  final Guard guard;
  final Future<void> Function() onRevoked;
  final HubImageInfo? initial; // tests
  const HubRunPage({super.key, required this.client, required this.serverName, required this.item, required this.tag, required this.canActContainers,
      required this.guard, required this.onRevoked, this.initial});
  @override
  State<HubRunPage> createState() => _HubRunPageState();
}

class _HubRunPageState extends State<HubRunPage> {
  HubImageInfo? info;
  TemplateJob? job;
  String? error, busy; // busy: pull | run
  final name = TextEditingController();
  final List<_Port> ports = [];
  final Map<String, bool> keep = {};
  final List<_Env> env = [];
  final Map<String, String> _keys = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) { _fill(widget.initial!); } else { _load(); }
  }

  @override
  void dispose() {
    _timer?.cancel();
    name.dispose();
    for (final p in ports) { p.host.dispose(); }
    for (final e in env) { e.name.dispose(); e.value.dispose(); }
    super.dispose();
  }

  void _fill(HubImageInfo x) {
    info = x;
    if (name.text.isEmpty) name.text = x.name;
    if (x.downloaded && ports.isEmpty && keep.isEmpty) {
      ports.addAll([for (final p in x.ports) _Port(p)..ip = x.vpn && p.proto == 'tcp' ? 'vpn' : '']);
      for (final v in x.volumes) { keep[v.target] = true; }
    }
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.hubImage(widget.tag.image);
      if (mounted) setState(() { _fill(x); error = null; });
    } catch (e) {
      if (e is ApiError && e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e is ApiError ? e.message : 'Could not reach the server.');
    }
  }

  Future<void> _pull() async {
    setState(() { busy = 'pull'; error = null; job = null; });
    final key = _keys['pull'] ??= newIdempotencyKey();
    try {
      final r = await widget.client.hubPull(widget.tag.image, key);
      _keys.remove('pull');
      _follow(r.job, then: _load);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove('pull');
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; });
    }
  }

  List<String> _choices(HubPort p) => [for (final ip in listenChoices) if (ip != 'vpn' || ((info?.vpn ?? false) && p.proto == 'tcp')) ip];

  String? _problem() {
    if (!containerNameRe.hasMatch(name.text.trim())) return 'A name is letters, digits, _ . and -, starting with a letter or digit.';
    final seen = <String>{};
    for (final p in ports) {
      final h = int.tryParse(p.host.text.trim());
      if (h == null || h < 1 || h > 65535) return 'Port ${p.p.container}: a number from 1 to 65535.';
      if (!seen.add('$h/${p.p.proto}')) return 'Port $h is used twice.';
    }
    final names = <String>{};
    for (final e in env) {
      final n = e.name.text.trim();
      if (n.isEmpty && e.value.text.isEmpty) continue;
      if (!hubEnvRe.hasMatch(n)) return 'A variable\'s name is letters, digits and _, not starting with a digit.';
      if (!names.add(n)) return '$n is there twice.';
    }
    return null;
  }

  Future<void> _start() async {
    final x = info;
    if (x == null) return;
    final bad = _problem();
    if (bad != null) { setState(() => error = bad); return; }
    final n = name.text.trim();
    final kept = [for (final v in x.volumes) if (keep[v.target] ?? false) v];
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Start ${widget.item.name}:${widget.tag.name} as $n?',
      action: 'Start',
      authReason: 'Start the container $n on ${widget.serverName}',
      needs: (c) => c.templates,
      impacts: [
        for (final p in ports) 'Port ${p.host.text.trim()} → ${p.p.container}/${p.p.proto}: ${listenWords(p.ip).toLowerCase()}'
            '${p.ip == '' ? ': anyone who can reach this server can reach it' : ''}.',
        if (kept.isNotEmpty) 'Its folders: ${kept.map((v) => '${x.base}/$n/${v.folder}').join(', ')} (made when missing).',
        if (x.volumes.length > kept.length) 'What it keeps in the other folders is lost when the container is removed.',
        if (!widget.item.official) 'Made by ${widget.item.publisher}, not Docker.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = 'run'; error = null; job = null; });
    final key = _keys['run'] ??= newIdempotencyKey();
    try {
      final r = await widget.client.hubRun(widget.tag.image, n, [for (final p in ports) (int.parse(p.host.text.trim()), p.p.container, p.p.proto, p.ip)],
          [for (final v in kept) v.target], {for (final e in env) if (e.name.text.trim().isNotEmpty) e.name.text.trim(): e.value.text}, key);
      _keys.remove('run');
      _follow(r.job);
    } on ApiError catch (e) {
      if (e.status != 0) _keys.remove('run');
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not reach the server.'; busy = null; });
    }
  }

  Future<void> _follow(String id, {Future<void> Function()? then}) async {
    _timer?.cancel();
    try {
      final j = await widget.client.hubJob(id);
      if (!mounted) return;
      setState(() => job = j);
      if (j.running) { _timer = Timer(const Duration(seconds: 2), () => _follow(id, then: then)); return; }
      setState(() => busy = null);
      if (j.ok && then != null) await then();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() { error = e.message; busy = null; });
    } catch (_) {
      if (mounted) _timer = Timer(const Duration(seconds: 4), () => _follow(id, then: then));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = info, j = job, it = widget.item;
    final n = name.text.trim().isEmpty ? 'NAME' : name.text.trim();
    return Scaffold(
      appBar: plainBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
        Panel(child: Row(children: [
          ContainerLogo(client: widget.client, name: it.icon, color: c.brand, size: 52),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${it.name}:${widget.tag.name}', style: TextStyle(color: c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
            Text(it.by, style: TextStyle(color: it.official ? c.ok : c.muted, fontSize: 12.5)),
            Text(widget.tag.image, style: TextStyle(color: c.muted, fontSize: 11.5)),
          ])),
        ])),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
        if (x == null && error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        if (x != null && !x.downloaded) ...[
          const SectionTitle('Download'),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('An image from Docker Hub brings no settings of its own. Once it is downloaded, its ports and folders are read from the image itself '
                'and filled in here.${widget.tag.size > 0 ? ' It is about ${hubSize(widget.tag.size)}.' : ''}', style: TextStyle(color: c.ink, fontSize: 13.5)),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: busy != null ? null : _pull,
                icon: busy == 'pull' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_rounded),
                label: const Text('Download it')),
          ])),
        ],
        if (x != null && x.downloaded) ...[
          const SectionTitle('Container'),
          Panel(child: TextField(
            controller: name, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, autocorrect: false,
            decoration: InputDecoration(labelText: 'Name', helperText: 'Its folders are under ${x.base}/$n'),
            onChanged: (_) => setState(() {}),
          )),
          const SectionTitle('Ports'),
          if (ports.isEmpty) Panel(child: Text('The image declares no ports. If it serves a page, its own page says which port to publish: add it on the web panel.',
              style: TextStyle(color: c.muted, fontSize: 13))),
          if (ports.isNotEmpty) Panel(child: Column(children: [
            for (final p in ports) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                SizedBox(width: 110, child: TextField(
                  controller: p.host, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'On the server'),
                )),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('→ ${p.p.container}/${p.p.proto}', style: TextStyle(color: c.ink))),
                Expanded(child: DropdownButtonFormField<String>(
                  initialValue: _choices(p.p).contains(p.ip) ? p.ip : '', isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Who can reach it'),
                  items: [for (final ip in _choices(p.p)) DropdownMenuItem(value: ip, child: Text(listenWords(ip)))],
                  onChanged: (v) => setState(() => p.ip = v ?? ''),
                )),
              ]),
              if (p.ip == '') Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                  'On all addresses, anyone who can reach this server can reach it.', style: TextStyle(color: c.warn, fontSize: 12))),
            ])),
          ])),
          const SectionTitle('Folders'),
          if (x.volumes.isEmpty) Panel(child: Text('The image declares no folders. If it keeps data, add a folder on the web panel, or it is lost when the container is removed.',
              style: TextStyle(color: c.warn, fontSize: 13))),
          if (x.volumes.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            for (final v in x.volumes) CheckboxListTile(
              value: keep[v.target] ?? false, onChanged: (b) => setState(() => keep[v.target] = b ?? false),
              title: Text(v.target, style: TextStyle(color: c.ink, fontSize: 14)),
              subtitle: Text((keep[v.target] ?? false) ? 'Kept in ${x.base}/$n/${v.folder}' : 'Not kept: lost when the container is removed',
                  style: TextStyle(color: (keep[v.target] ?? false) ? c.muted : c.warn, fontSize: 12.5)),
            ),
          ])),
          const SectionTitle('Variables'),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('The image\'s own variables apply already. Add any its page asks for.', style: TextStyle(color: c.muted, fontSize: 12.5)),
            for (final (i, e) in env.indexed) Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
              Expanded(child: TextField(controller: e.name, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, autocorrect: false, decoration: const InputDecoration(labelText: 'Name'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: e.value, onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, autocorrect: false, decoration: const InputDecoration(labelText: 'Value'))),
              IconButton(tooltip: 'Remove', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() { final r = env.removeAt(i); r.name.dispose(); r.value.dispose(); })),
            ])),
            if (env.length < 50) Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                onPressed: () => setState(() => env.add(_Env())), icon: const Icon(Icons.add_rounded), label: const Text('Add a variable'))),
          ])),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: (busy != null || ((j?.ok ?? false) && j?.container != null)) ? null : _start,
              icon: busy == 'run' ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow_rounded),
              label: const Text('Start')),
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
        ]))),
      ]),
    );
  }
}
