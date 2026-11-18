import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'api.dart';
import 'models.dart';
import 'ui.dart';

class PairPage extends StatefulWidget {
  final Future<void> Function(Pairing) onPaired;
  const PairPage({super.key, required this.onPaired});
  @override
  State<PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<PairPage> {
  bool busy = false, manual = false;
  String? error;
  final host = TextEditingController(), fp = TextEditingController(), code = TextEditingController();

  Future<void> _go(PairPayload p) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    final client = PanelClient(p.host, p.fingerprint);
    try {
      final pairing = await client.pair(p.code, 'Phone');
      await widget.onPaired(pairing);
    } on ApiError catch (e) {
      if (mounted) setState(() { error = e.message; busy = false; });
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
    if (p == null) { setState(() => error = 'Check the address, the 64-character fingerprint and the code.'); return; }
    _go(p);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Align(alignment: Alignment.centerLeft, child: IconBadge(Icons.dns_rounded, Palette.brand, size: 52)),
              const SizedBox(height: 18),
              const Text('Pair with your panel', style: TextStyle(color: Palette.ink, fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('On the panel open Accounts, Panel access, Phones. Add a phone, then scan the square.', style: TextStyle(color: Palette.muted, fontSize: 14.5, height: 1.35)),
              const SizedBox(height: 18),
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
                    TextField(controller: host, decoration: const InputDecoration(labelText: 'Panel address', hintText: '192.168.1.5:8443')),
                    const SizedBox(height: 12),
                    TextField(controller: fp, decoration: const InputDecoration(labelText: 'Certificate fingerprint', hintText: '64 hex characters')),
                    const SizedBox(height: 12),
                    TextField(controller: code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Pairing code', hintText: 'ABCD-EFGH-JKLM')),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: busy ? null : _typed, child: const Text('Pair')),
                  ]),
                ),
              if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(error!)),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => setState(() { manual = !manual; error = null; }),
                child: Text(manual ? 'Scan the square instead' : 'Type the details instead'),
              ),
            ]),
          ),
        ),
      );
}
