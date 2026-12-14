import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'containers.dart';
import 'containers_page.dart' show toneColor;
import 'safety.dart';
import 'ui.dart';

/// Update all (panel 7.9.33) on the Containers screen: the button, and the progress of the run (also of the daily
/// automatic update, while it runs), followed every 3 seconds until it ends.
class UpdateAllCard extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final int count; // containers with a newer image, as the list shows
  final bool canStart; // administrators on a full phone
  final Guard guard;
  final Future<void> Function() onRevoked;
  final Future<void> Function() onEnded; // reload the list
  const UpdateAllCard({super.key, required this.client, required this.serverName, required this.count, required this.canStart,
      required this.guard, required this.onRevoked, required this.onEnded});
  @override
  State<UpdateAllCard> createState() => _UpdateAllCardState();
}

class _UpdateAllCardState extends State<UpdateAllCard> {
  UpdateAllProgress? p;
  String? error;
  bool busy = false, ranHere = false;
  String? _key;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _follow() async {
    _poll?.cancel();
    try {
      final x = await widget.client.containerUpdateAllProgress();
      if (!mounted) return;
      final wasOn = p?.on ?? false;
      setState(() { p = x; error = null; });
      if (x.on) {
        _poll = Timer(const Duration(seconds: 3), _follow);
      } else if (wasOn) {
        await widget.onEnded();
      }
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted && ranHere) setState(() => error = e.message);
    } catch (_) {
      if (mounted && (p?.on ?? false)) _poll = Timer(const Duration(seconds: 6), _follow); // it goes on on the server; ask again
    }
  }

  Future<void> _start() async {
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Update all on ${widget.serverName}?',
      action: 'Update all',
      authReason: 'Update all containers on ${widget.serverName}',
      needs: (c) => c.containerUpdateAll,
      impacts: [
        'Every container and stack with a newer image is updated, one after another. Each one is unavailable for a moment.',
        'Each new one is watched for a while; if it stops, restarts or turns unhealthy, the old one is put back as it was.',
        'A stopped container, a job in the middle of its run and an update rolled back before are skipped.',
        'Their data in volumes and folders stays. It can take several minutes; you can leave this screen.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = true; error = null; ranHere = true; });
    _key ??= newIdempotencyKey();
    try {
      final x = await widget.client.containerUpdateAll(_key!);
      _key = null;
      if (!mounted) return;
      setState(() => p = x);
      _poll = Timer(const Duration(seconds: 3), _follow);
    } on ApiError catch (e) {
      if (e.status != 0) _key = null; // the server answered: a new press is a new run
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
      if (e.status == 409) _follow();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final x = p;
    final running = x?.on ?? false;
    // the last run is shown while it goes on, after one started here, or for 30 minutes after it ended
    final recent = x != null && x.ran && (running || ranHere || DateTime.now().millisecondsSinceEpoch ~/ 1000 - x.ended < 1800);
    final showButton = widget.canStart && widget.count > 0 && !running;
    if (!recent && !showButton && error == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!)),
      if (showButton) FilledButton.icon(
          onPressed: busy ? null : _start,
          icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.system_update_alt_rounded),
          label: Text('Update all (${widget.count})')),
      if (x != null && recent) Padding(padding: EdgeInsets.only(top: showButton ? 10 : 0), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (running) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else Icon(x.rolledBack > 0 || x.updated < x.done.length ? Icons.info_rounded : Icons.check_circle_rounded,
              color: x.rolledBack > 0 || x.updated < x.done.length ? c.warn : c.ok, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(x.headline, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
        ]),
        if (running && x.total > 0) Padding(padding: const EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(value: x.done.length / x.total, minHeight: 4, borderRadius: BorderRadius.circular(2))),
        for (final r in x.done) Padding(padding: const EdgeInsets.only(top: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.name}${r.kind == 'stack' ? ' (stack)' : ''}', style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
            if (!r.ok && r.why.isNotEmpty) Text(r.why, style: TextStyle(color: c.muted, fontSize: 12)),
          ])),
          Pill(r.words, toneColor(context, r.tone)),
        ])),
        if (x.skipped.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(
            'Skipped: ${x.skipped.map((s) => '${s.$1} (${s.$2})').join('; ')}.', style: TextStyle(color: c.muted, fontSize: 12))),
        if (!running && x.rolledBack > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
            'A rolled-back update runs as before and is not tried again until there is yet another version (or Try again on the web).',
            style: TextStyle(color: c.muted, fontSize: 12))),
      ]))),
    ]));
  }
}
