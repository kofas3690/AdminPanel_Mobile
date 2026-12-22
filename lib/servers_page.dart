import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'cert_proof.dart';
import 'home_look.dart';
import 'models.dart';
import 'pair_page.dart';
import 'profiles.dart';
import 'servers.dart';
import 'ui.dart';

Color statusColor(BuildContext context, String s) => switch (s) {
      'ok' => context.c.ok,
      'warning' => context.c.warn,
      'critical' || 'revoked' => context.c.bad,
      _ => context.c.muted,
    };

String _checked(ServerProfile s) {
  if (s.checkedAt == 0) return '';
  final age = DateTime.now().millisecondsSinceEpoch ~/ 1000 - s.checkedAt;
  return ' - ${formatAge(age < 0 ? 0 : age)}';
}

/// The server switcher: every paired server with its last known health, all refreshed when it opens.
Future<void> showServerPicker(BuildContext context, ServerManager m) {
  final nav = Navigator.of(context);
  return showGlassSheet<void>(context, (_) => _PickerSheet(manager: m, nav: nav));   // 0.74.5: glass, with the lights
}

class _PickerSheet extends StatefulWidget {
  final ServerManager manager;
  final NavigatorState nav;
  const _PickerSheet({required this.manager, required this.nav});
  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  @override
  void initState() { super.initState(); widget.manager.refreshAll(); }

  @override
  Widget build(BuildContext context) {
    final m = widget.manager;
    return SafeArea(
      child: ListenableBuilder(
        listenable: m,
        builder: (context, _) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 8, 4),
              child: Row(children: [
                Expanded(child: Text('Servers', style: TextStyle(color: context.c.ink, fontSize: 20, fontWeight: FontWeight.w800))),
                IconButton(tooltip: 'Check all now', icon: const Icon(Icons.refresh_rounded), onPressed: () => m.refreshAll(force: true)),
              ]),
            ),
            if (m.servers.length > 1) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 10), child: _counts(context, m)),   // 0.74.0
            Flexible(
              // 0.74.5: the list fades under the counts and the buttons instead of being cut off by a hard line
              child: fadeEdges(ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(12, 8, 12, 12), children: [
                for (final s in m.servers) _row(context, m, s),
              ])),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(children: [
                Expanded(child: OutlinedButton.icon(
                  style: glassButton(context),
                  icon: const Icon(Icons.add_rounded), label: Text('Add server'),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.nav.push(MaterialPageRoute(builder: (_) => PairPage(
                      onPaired: (p) => m.tryAdd(p), check: (p) => m.plan(p.host, p.fingerprint).error)));
                  },
                )),
                SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(
                  style: glassButton(context),
                  icon: const Icon(Icons.tune_rounded), label: Text('Manage'),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.nav.push(MaterialPageRoute(builder: (_) => ManageServersPage(manager: m)));
                  },
                )),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// How many servers there are, how many are healthy, and how many need a look (0.74.0).
  Widget _counts(BuildContext context, ServerManager m) {
    final c = context.c;
    final ok = m.servers.where((s) => s.status == 'ok').length;
    final look = m.servers.where((s) => s.status == 'warning' || s.status == 'critical' || s.status == 'offline' || s.status == 'revoked').length;
    Widget tile(String k, String v, Color col) => Expanded(child: Card(child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
            Text(v, style: TextStyle(color: col, fontSize: 22, fontWeight: FontWeight.w700)),
          ]),
        )));
    return Row(children: [
      tile('Servers', '${m.servers.length}', c.ink),
      const SizedBox(width: 8),
      tile('Healthy', '$ok', c.ok),
      const SizedBox(width: 8),
      tile('Need a look', '$look', look > 0 ? c.warn : c.ink),
    ]);
  }

  /// One server: its logo (or the icon chosen for it), name, system and address, a status pill and a small health ring.
  /// The server on screen is outlined (0.74.0, the new look).
  Widget _row(BuildContext context, ServerManager m, ServerProfile s) {
    final c = context.c;
    final isActive = s.id == m.activeId;
    final busy = m.checking.contains(s.id);
    final logo = m.logos[s.id];
    final live = s.status == 'ok' || s.status == 'warning' || s.status == 'critical';
    final sys = m.systems[s.id];
    final b = Theme.of(context).brightness;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isActive ? Palette.tint(c.brand) : glassFill(b),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isActive ? c.brand.withAlpha(170) : glassEdge(b), width: isActive ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () { Navigator.pop(context); m.select(s.id); },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              logo != null ? LogoTile(logo, size: 46) : IconBadge(s.iconData, s.tint, size: 46),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 15))),
                  if (isActive) Padding(padding: const EdgeInsets.only(left: 8), child: Text('THIS ONE', style: TextStyle(color: c.brand, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6))),
                ]),
                const SizedBox(height: 2),
                Text(busy ? 'Checking...' : '${sys == null ? '' : '$sys - '}${s.pairing.host}${_checked(s)}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.muted, fontSize: 12.5)),
                const SizedBox(height: 6),
                Pill(statusLabel(s.status), statusColor(context, s.status)),
              ])),
              const SizedBox(width: 8),
              MiniRing(live ? m.scores[s.id] : null),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Rename, recolour, re-pair or unpair each server on its own.
class ManageServersPage extends StatelessWidget {
  final ServerManager manager;
  const ManageServersPage({super.key, required this.manager});

  Future<void> _unpair(BuildContext context, ServerProfile s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Unpair ${s.name}?'),
        content: Text('This phone is removed from that panel and its sign-in is deleted from the phone. Your other servers are not affected. To use it again you pair again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: context.c.bad), onPressed: () => Navigator.pop(c, true), child: Text('Unpair')),
        ],
      ),
    );
    if (ok != true) return;
    if (!s.revoked) {
      final c = PanelClient(s.pairing.host, s.pairing.fingerprint, token: s.pairing.token);
      try { await c.unpair(); } catch (_) {} // best effort: the phone forgets the server either way
      c.close();
    }
    await manager.remove(s.id);
  }

  void _edit(BuildContext context, ServerProfile s) => showAppSheet<void>(
        context: context, isScrollControlled: true, showDragHandle: true,
        builder: (_) => _EditSheet(manager: manager, profile: s),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Manage servers')),
        body: ListenableBuilder(
          listenable: manager,
          builder: (context, _) => ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            for (final s in manager.servers)
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(children: [
                    IconBadge(s.iconData, s.tint),
                    SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.ink, fontWeight: FontWeight.w700, fontSize: 15.5)),
                      SizedBox(height: 2),
                      Text('${s.pairing.host}${s.pairing.user.isEmpty ? '' : ' - ${s.pairing.user}'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12.5)),
                      SizedBox(height: 6),
                      Wrap(spacing: 6, children: [
                        Pill(statusLabel(s.status), statusColor(context, s.status)),
                        if (s.pairing.readOnly) Pill('Look only', context.c.muted),
                        if (s.id == manager.activeId) Pill('On screen', context.c.brand),
                      ]),
                    ])),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'edit') {
                          _edit(context, s);
                        } else if (v == 'repair') {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => PairPage(
                            repair: s, onPaired: (p) => manager.tryAdd(p, replaceId: s.id),
                            check: (p) => manager.plan(p.host, p.fingerprint, replaceId: s.id).error)));
                        } else {
                          _unpair(context, s);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit: name, address, colour')),   // 0.75.3: the address too
                        PopupMenuItem(value: 'repair', child: Text('Re-pair')),
                        PopupMenuItem(value: 'unpair', child: Text('Unpair')),
                      ],
                    ),
                  ]),
                ),
              ),
            SizedBox(height: 6),
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded), label: Text('Add server'),
              onPressed: manager.servers.length >= maxServers ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => PairPage(
                onPaired: (p) => manager.tryAdd(p), check: (p) => manager.plan(p.host, p.fingerprint).error))),
            ),
            SizedBox(height: 12),
            Notice('Each server is separate: its own sign-in, alerts and cached data. A server whose panel refuses this phone shows as Revoked and the others keep working. The certificate a server was paired with never changes unless you choose Re-pair.', color: context.c.muted),
          ]),
        ),
      );
}

class _EditSheet extends StatefulWidget {
  final ServerManager manager;
  final ServerProfile profile;
  const _EditSheet({required this.manager, required this.profile});
  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final TextEditingController name = TextEditingController(text: widget.profile.name);
  late int color = widget.profile.color % serverColors.length;
  late int icon = widget.profile.icon % serverIcons.length;
  late final TextEditingController address = TextEditingController(text: widget.profile.pairing.host);   // 0.75.3
  String? addressError;
  bool checking = false;

  @override
  void dispose() { name.dispose(); address.dispose(); super.dispose(); }

  Future<void> _save() async {
    final nav = Navigator.of(context);
    final p = widget.profile.pairing;
    final typed = PairPayload.cleanHost(address.text);
    if (typed == null) {
      setState(() => addressError = 'Type the address as 192.168.1.5:9443 or panel.example.com:9443, with no path.');
      return;
    }
    if (typed.toLowerCase() != p.host.toLowerCase()) {
      // 0.75.3: the panel moved (its port changed). Make sure the same panel answers there, with the certificate this
      // phone trusts, before the phone uses the new address.
      final clash = widget.manager.plan(typed, p.fingerprint, replaceId: widget.profile.id).error;
      if (clash != null) { setState(() => addressError = clash); return; }
      setState(() { checking = true; addressError = null; });
      final c = PanelClient(typed, p.fingerprint, token: p.token);
      String? problem, proved;
      try {
        await c.capabilities();
      } on ApiError catch (e) {
        if (e.status == 0) problem = e.message;   // nothing answered, or not with this panel's certificate
      } catch (_) {
        problem = 'Nothing answered at $typed.';
      } finally {
        c.close();
      }
      // 0.75.6 (panel 7.9.79): another certificate there. Keep the address only if the panel proves it is its own.
      if (problem != null && c.certChangedTo != null) {
        proved = await proveNewCertificate(host: typed, phoneId: p.phoneId, token: p.token);
        if (proved != null) problem = null;
      }
      if (!mounted) return;
      if (problem != null) {
        setState(() { checking = false; addressError = '$problem The address was not changed.'; });
        return;
      }
      final err = await widget.manager.moveHost(widget.profile.id, typed);
      if (!mounted) return;
      if (err != null) { setState(() { checking = false; addressError = err; }); return; }
      if (proved != null) await widget.manager.repin(widget.profile.id, proved);
    }
    await widget.manager.rename(widget.profile.id, name.text);
    await widget.manager.restyle(widget.profile.id, color: color, icon: icon);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(child: Padding(   // 0.75.3: room for the keyboard with the address field
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, controller: name, maxLength: 40, decoration: InputDecoration(labelText: 'Name')),
          SizedBox(height: 8),
          // 0.75.3: when the panel's port changed, type the new one here; the phone keeps its pairing
          TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, controller: address, keyboardType: TextInputType.url,
              autocorrect: false, enableSuggestions: false,
              onChanged: (_) { if (addressError != null) setState(() => addressError = null); },
              decoration: InputDecoration(labelText: 'Address', errorText: addressError, errorMaxLines: 4,
                  helperText: 'Changed the panel\'s port? Type the new one here. No new code is needed.', helperMaxLines: 2)),
          SizedBox(height: 16),
          Text('Colour', style: TextStyle(color: context.c.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
          SizedBox(height: 8),
          Wrap(spacing: 12, children: [
            for (var i = 0; i < serverColors.length; i++)
              GestureDetector(
                onTap: () => setState(() => color = i),
                child: Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(color: serverColors[i], shape: BoxShape.circle, border: Border.all(color: color == i ? context.c.ink : Colors.transparent, width: 3)),
                ),
              ),
          ]),
          SizedBox(height: 16),
          Text('Icon', style: TextStyle(color: context.c.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
          SizedBox(height: 8),
          Wrap(spacing: 12, children: [
            for (var i = 0; i < serverIcons.length; i++)
              GestureDetector(
                onTap: () => setState(() => icon = i),
                child: Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: icon == i ? Palette.tint(serverColors[color]) : Colors.transparent, borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: icon == i ? serverColors[color] : context.c.border)),
                  child: Icon(serverIcons[i], color: serverColors[color]),
                ),
              ),
          ]),
          SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: checking ? null : _save,
              child: Text(checking ? 'Checking the new address...' : 'Save'))),
        ]),
      ));
}

/// Shown instead of the dashboard when the panel refused this phone's sign-in (401): revoked on the panel, or the
/// person was removed. Only this server is affected; the others are one tap away.
class RevokedPage extends StatelessWidget {
  final ServerManager manager;
  final ServerProfile profile;
  const RevokedPage({super.key, required this.manager, required this.profile});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(profile.name, overflow: TextOverflow.ellipsis),
          actions: [if (manager.servers.length > 1) IconButton(tooltip: 'Servers', icon: const Icon(Icons.swap_horiz_rounded), onPressed: () => showServerPicker(context, manager))],
        ),
        body: Padding(
          padding: EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(alignment: Alignment.centerLeft, child: IconBadge(Icons.lock_person_rounded, context.c.bad, size: 56)),
            SizedBox(height: 18),
            Text('This phone was signed out', style: TextStyle(color: context.c.ink, fontSize: 24, fontWeight: FontWeight.w800)),
            SizedBox(height: 8),
            Text('${profile.pairing.host} no longer accepts this phone. It was probably unpaired on the panel or the account was removed. Your other servers are not affected.', style: TextStyle(color: context.c.muted, fontSize: 14.5, height: 1.4)),
            SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.qr_code_scanner_rounded), label: Text('Pair again'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PairPage(
                repair: profile, onPaired: (p) => manager.tryAdd(p, replaceId: profile.id),
                check: (p) => manager.plan(p.host, p.fingerprint, replaceId: profile.id).error))),
            ),
            SizedBox(height: 10),
            OutlinedButton(onPressed: () => manager.remove(profile.id), child: Text('Remove this server from the phone')),
          ]),
        ),
      );
}
