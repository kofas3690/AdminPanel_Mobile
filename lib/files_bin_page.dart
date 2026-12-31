import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'files.dart';
import 'models.dart' show formatBytes, formatWhen;
import 'safety.dart' show Guard;
import 'ui.dart';

/// The recycle bin (panel 7.9.123) on the phone: what is in it, and putting things back. Emptying it is done on the web panel.
class FilesBinPage extends StatefulWidget {
  final PanelClient client;
  final String account;
  final Guard guard;
  final Future<void> Function() onRevoked;
  const FilesBinPage({super.key, required this.client, required this.account, required this.guard, required this.onRevoked});
  @override
  State<FilesBinPage> createState() => _FilesBinPageState();
}

class _FilesBinPageState extends State<FilesBinPage> {
  BinList? bin;
  String? error, done;
  bool loading = true, busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _failed(Object e) async {
    if (e is ApiError && e.unauthorised) {
      await widget.onRevoked();
      return;
    }
    if (mounted) {
      setState(() {
        loading = busy = false;
        error = e is! ApiError ? 'Could not reach the server.' : needsConnect(e) ? 'The connection has ended. Go back and connect again.' : e.message;
      });
    }
  }

  Future<void> _load() async {
    try {
      final b = await widget.client.fileBin(widget.account);
      if (mounted) setState(() { bin = b; loading = false; });
    } catch (e) {
      await _failed(e);
    }
  }

  Future<void> _back(BinItem i, {bool beside = false}) async {
    if (busy) return;
    if (!beside) {
      final ok = await widget.guard.safety.authorise('Put back ${nameOf(i.path)}');
      if (!mounted) return;
      if (!ok.ok) {
        setState(() => error = ok.message ?? 'Not confirmed. Nothing was sent.');
        return;
      }
    }
    setState(() { busy = true; error = done = null; });
    try {
      final r = await widget.client.fileBinRestore(widget.account, [i], beside, newIdempotencyKey());
      if (!mounted) return;
      setState(() {
        busy = false;
        if (r.restored.isNotEmpty) done = 'Back: ${r.restored.first}';
        if (r.why.isNotEmpty && !r.there) error = r.why;
      });
      if (r.there && !beside) {
        final go = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          title: Text('Something else is called ${nameOf(i.path)} now'),
          content: const Text('It is not written over. Put this one beside it, with (restored) in its name?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Put it beside')),
          ],
        ));
        if (go == true && mounted) await _back(i, beside: true);
        return;
      }
      await _load();
    } catch (e) {
      await _failed(e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: plainBar(),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
            PageHeading('Recycle bin', subtitle: widget.account),
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
            if (done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(done!, color: context.c.ok)),
            if (loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (bin != null) BinView(bin: bin!, busy: busy, onBack: _back),
          ]),
        ),
      );
}

class BinView extends StatelessWidget {
  final BinList bin;
  final bool busy;
  final void Function(BinItem) onBack;
  const BinView({super.key, required this.bin, required this.busy, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (bin.items.isEmpty) Panel(child: Text('The recycle bin is empty.', style: TextStyle(color: c.muted)))
      else Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
        for (final i in bin.items) Padding(padding: const EdgeInsets.fromLTRB(14, 8, 8, 8), child: Row(children: [
          Icon(i.dir ? Icons.folder_rounded : Icons.description_outlined, color: c.muted, size: 24),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nameOf(i.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 14.5)),
            Text(parentOf(i.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
            Text([
              formatWhen(DateTime.fromMillisecondsSinceEpoch(i.when * 1000)),
              if (i.size > 0) formatBytes(i.size),
              if (i.store == 'root') 'deleted with sudo',
            ].join(' - '), style: TextStyle(color: c.muted, fontSize: 12)),
          ])),
          TextButton(onPressed: busy ? null : () => onBack(i), child: const Text('Put back')),
        ])),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Text(
          'Items deleted in the panel are kept for ${bin.days} days.${bin.sudo ? '' : ' Items deleted with sudo show while sudo is on.'} The bin is emptied on the web panel.',
          style: TextStyle(color: c.muted, fontSize: 12.5))),
    ]);
  }
}
