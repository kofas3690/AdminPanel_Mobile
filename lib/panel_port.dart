import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'models.dart';
import 'safety.dart' show Guard;
import 'ui.dart';

/// The panel's own port on the phone (panel 7.9.83, contract section 53; app 0.76.2): shown in More, Connection, as the
/// web's Panel access page shows it. After a move the old port still answers for 14 days; an administrator on a full
/// phone can close it here. Never from the old port itself (the panel refuses; the app moves to the new port first).

/// Something that reached the panel on the old port since the move (panel 7.9.84; app 0.76.3).
class OldPortUser {
  final String kind, name, user, ip; // kind: phone | browser | server
  final bool vpn;
  final int last, count;
  const OldPortUser({required this.kind, required this.name, this.user = '', this.ip = '', this.vpn = false, required this.last, this.count = 1});

  static OldPortUser? tryParse(Object? j) {
    if (j is! Map) return null;
    final kind = j['kind'], name = j['name'], last = j['last'];
    if (kind is! String || name is! String || last is! int) return null;
    String s(Object? v) => v is String ? v : '';
    return OldPortUser(kind: kind, name: name, user: s(j['user']), ip: s(j['ip']), vpn: j['vpn'] == true, last: last,
        count: j['count'] is int ? j['count'] as int : 1);
  }

  /// "ops · 198.51.100.20 (VPN) · 3 times"
  String get detail {
    final who = kind == 'server' ? '' : (user.isEmpty ? 'not signed in' : user);
    return [if (who.isNotEmpty) who, if (ip.isNotEmpty) ip + (vpn ? ' (VPN)' : ''), count == 1 ? 'once' : '$count times'].join(' · ');
  }
}

/// "just now", "5 min ago", "3 h ago", "2 days ago"
String agoText(int t, {DateTime? now}) {
  final s = ((now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000) - t;
  if (s < 60) return 'just now';
  if (s < 3600) return '${s ~/ 60} min ago';
  if (s < 86400) return '${s ~/ 3600} h ago';
  final d = s ~/ 86400;
  return d == 1 ? '1 day ago' : '$d days ago';
}

class PanelPortInfo {
  final int? port, old, until, here;
  final List<OldPortUser>? users; // null: not sent (not an administrator, or a panel older than 7.9.84)
  const PanelPortInfo({this.port, this.old, this.until, this.here, this.users});

  static int? _p(Object? v) => v is int && v >= 1 && v <= 65535 ? v : null;

  static PanelPortInfo? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final old = _p(d['old']);
    final u = d['old_users'];
    return PanelPortInfo(port: _p(d['port']), old: old, until: old != null && d['until'] is int ? d['until'] as int : null, here: _p(d['here']),
        users: u is List ? u.map(OldPortUser.tryParse).whereType<OldPortUser>().toList() : null);
  }

  /// How many used the old port in the last 24 hours.
  int recent({DateTime? now}) {
    final n = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    return (users ?? const []).where((u) => n - u.last < 86400).length;
  }

  /// This phone itself still talks to the panel on the old port.
  bool get onOld => old != null && here == old;
}

class PanelPortSection extends StatefulWidget {
  final PanelClient client;
  final Guard guard;
  final bool canClose;
  final String serverName;
  final Future<void> Function() onRevoked;
  final PanelPortInfo? initial; // already known (tests); otherwise it is asked for
  const PanelPortSection({super.key, required this.client, required this.guard, required this.canClose, required this.serverName, required this.onRevoked, this.initial});
  @override
  State<PanelPortSection> createState() => _PanelPortSectionState();
}

class _PanelPortSectionState extends State<PanelPortSection> {
  PanelPortInfo? info;
  String? error, done;
  bool busy = false;
  String? _key; // one Idempotency-Key until the close succeeds

  @override
  void initState() {
    super.initState();
    info = widget.initial;
    if (info == null) _load();
  }

  Future<void> _load() async {
    try {
      final i = await widget.client.panelPort();
      if (mounted) setState(() { info = i; error = null; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    }
  }

  Future<void> _close() async {
    final i = info;
    if (i == null || i.old == null) return;
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Close the old port ${i.old}?',
      action: 'Close it',
      destructive: true,
      authReason: 'Close the old port of ${widget.serverName}',
      impacts: [
        'The panel stops answering on port ${i.old}. It goes on answering on port ${i.port}.',
        if (i.recent() > 0) '${i.recent()} ${i.recent() == 1 ? 'thing' : 'things'} used port ${i.old} in the last 24 hours (listed under Still using the old port).',
        'Bookmarks, other phones that have not moved yet and anything else still using port ${i.old} can no longer reach it there.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = true; error = null; });
    try {
      final r = await widget.client.closeOldPanelPort(_key ??= newIdempotencyKey());
      _key = null;
      if (mounted) setState(() { info = r; done = 'Port ${i.old} is closed. The panel answers on port ${r.port ?? i.port} only.'; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final i = info;
    final label = TextStyle(color: c.muted, fontSize: 12.5);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text("The panel's port", style: label),
      if (i == null && error == null) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      if (i != null) Text(i.port != null ? '${i.port}' : 'Not known (the panel may run without its setup)', style: TextStyle(color: c.ink, fontSize: 15, fontWeight: FontWeight.w700)),
      if (i != null && i.old != null) ...[
        const SizedBox(height: 6),
        Text('The old port ${i.old} still answers${i.until != null ? ' until ${formatWhen(DateTime.fromMillisecondsSinceEpoch(i.until! * 1000))}' : ''}, '
            'so bookmarks and phones can move. Then it closes by itself.', style: label),
        if (i.onOld)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('This phone still uses the old port. Open Home once and it moves to port ${i.port} by itself.',
              style: TextStyle(color: c.warn, fontSize: 12.5)))
        else if (widget.canClose)
          Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(
            onPressed: busy ? null : _close,
            icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lock_outline_rounded, size: 18),
            label: const Text('Close the old port now'),
          )),
      ],
      if (i != null && i.old != null && i.users != null) ...[
        const SizedBox(height: 12),
        Text('Still using the old port', style: label),
        if (i.users!.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('Nothing has reached the panel on the old port since the move.', style: label))
        else
          for (final u in i.users!.take(12))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(u.kind == 'phone' ? Icons.smartphone_rounded : u.kind == 'server' ? Icons.dns_outlined : Icons.public_rounded, color: c.muted, size: 20),
              title: Text(u.name, style: TextStyle(color: c.ink, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${u.detail} · ${agoText(u.last)}', style: label, maxLines: 2),
            ),
        if (i.users!.length > 12) Text('and ${i.users!.length - 12} more (the web panel lists them all)', style: label),
      ],
      if (done != null) Padding(padding: const EdgeInsets.only(top: 8), child: Notice(done!, color: c.ok)),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Notice(error!)),
    ]);
  }
}
