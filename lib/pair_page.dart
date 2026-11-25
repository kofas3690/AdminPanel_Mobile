import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'api.dart';
import 'models.dart';
import 'profiles.dart';
import 'ui.dart';

class PairPage extends StatefulWidget {
  /// Saves the new pairing. Returns why it could not (shown to the person), or null when it worked.
  final Future<String?> Function(Pairing) onPaired;
  /// Asked before the one-time code is used up: a reason the pairing must not happen (same address, too many servers), or null.
  final String? Function(PairPayload)? check;
  /// Set when re-pairing a server: the only case in which its certificate fingerprint may change.
  final ServerProfile? repair;
  final String? notice;
  final Future<void> Function()? onReset; // offered next to the notice when saved data could not be read
  const PairPage({super.key, required this.onPaired, this.check, this.repair, this.notice, this.onReset});
  @override
  State<PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<PairPage> {
  bool busy = false, manual = false;
  String? error;
  final host = TextEditingController(), fp = TextEditingController(), code = TextEditingController();

  String? _declined; // a code the person already said no to (the camera keeps seeing the same square)

  Future<void> _go(PairPayload p) async {
    if (busy || p.code == _declined) return;
    setState(() { busy = true; error = null; });
    final why = widget.check?.call(p);
    if (why != null) {
      _declined = p.code;
      setState(() { error = why; busy = false; });
      return;
    }
    final r = widget.repair;
    if (r != null && p.fingerprint != PairPayload.normaliseFingerprint(r.pairing.fingerprint)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Different certificate'),
          content: Text('${r.name} now presents a different certificate than the one this phone trusted. Continue only if you reinstalled the panel or replaced its certificate yourself. If you did not, someone else may be answering at that address.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Trust the new certificate')),
          ],
        ),
      );
      if (ok != true) {
        _declined = p.code;
        if (mounted) setState(() => busy = false);
        return;
      }
    }
    if (!mounted) return;
    final client = PanelClient(p.host, p.fingerprint);
    try {
      final pairing = await client.pair(p.code, 'Phone');
      final err = await widget.onPaired(pairing);
      if (err != null && mounted) setState(() { error = err; busy = false; });
      // on success the screen is replaced by the new server's dashboard
    } on ApiError catch (e) {
      if (mounted) setState(() { error = e.message; busy = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'Pairing failed. Check the code and try again.'; busy = false; });
    } finally {
      client.close();
    }
  }

  void _scanned(BarcodeCapture cap) {
    for (final b in cap.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      Object? j;
      try { j = jsonDecode(raw); } catch (_) { continue; }
      final p = PairPayload.parse(j);
      if (p != null) { _go(p); return; }
    }
  }

  void _typed() {
    final p = PairPayload.parse({'v': 1, 'host': host.text.trim(), 'fp': fp.text, 'code': code.text});
    _declined = null;
    if (p == null) { setState(() => error = 'Check the address, the 64-character fingerprint and the code.'); return; }
    _go(p);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Navigator.canPop(context) ? AppBar(title: Text(widget.repair == null ? 'Add a server' : 'Re-pair ${widget.repair!.name}')) : null,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(alignment: Alignment.centerLeft, child: IconBadge(Icons.dns_rounded, context.c.brand, size: 52)),
              SizedBox(height: 18),
              Text(widget.repair == null ? 'Pair with your panel' : 'Pair again', style: TextStyle(color: context.c.ink, fontSize: 28, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('On the panel open Accounts, Panel access, Phones. Add a phone, then scan the square.', style: TextStyle(color: context.c.muted, fontSize: 14.5, height: 1.35)),
              SizedBox(height: 18),
              if (!manual)
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(fit: StackFit.expand, children: [
                      MobileScanner(onDetect: _scanned),
                      IgnorePointer(child: Center(child: Container(
                        width: 230, height: 230,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: Colors.white, width: 3)),
                      ))),
                    ]),
                  ),
                ),
              if (manual)
                Expanded(
                  child: ListView(children: [
                    TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, controller: host, decoration: InputDecoration(labelText: 'Panel address', hintText: '192.168.1.5:8443')),
                    SizedBox(height: 12),
                    TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.next, controller: fp, decoration: InputDecoration(labelText: 'Certificate fingerprint', hintText: '64 hex characters')),
                    SizedBox(height: 12),
                    TextField(onTapOutside: (_) => hideKeyboard(), textInputAction: TextInputAction.done, controller: code, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: 'Pairing code', hintText: 'ABCD-EFGH-JKLM')),
                    SizedBox(height: 16),
                    FilledButton(onPressed: busy ? null : _typed, child: Text('Pair')),
                  ]),
                ),
              if (busy) Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
              if (error == null && widget.notice != null) Padding(padding: EdgeInsets.only(top: 12), child: Notice(widget.notice!)),
              if (error == null && widget.notice != null && widget.onReset != null) Center(child: TextButton(onPressed: () => widget.onReset!(), child: const Text('Reset saved data'))),
              if (error != null) Padding(padding: EdgeInsets.only(top: 12), child: Notice(error!)),
              SizedBox(height: 4),
              TextButton(
                onPressed: () => setState(() { manual = !manual; error = null; }),
                child: Text(manual ? 'Scan the square instead' : 'Type the details instead'),
              ),
            ]),
          ),
        ),
      );
}
