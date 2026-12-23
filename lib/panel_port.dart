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

class PanelPortInfo {
  final int? port, old, until, here;
  const PanelPortInfo({this.port, this.old, this.until, this.here});

  static int? _p(Object? v) => v is int && v >= 1 && v <= 65535 ? v : null;

  static PanelPortInfo? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null) return null;
    final old = _p(d['old']);
    return PanelPortInfo(port: _p(d['port']), old: old, until: old != null && d['until'] is int ? d['until'] as int : null, here: _p(d['here']));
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
      if (done != null) Padding(padding: const EdgeInsets.only(top: 8), child: Notice(done!, color: c.ok)),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Notice(error!)),
    ]);
  }
}
