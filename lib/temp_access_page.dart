import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'approvals.dart' show leftText;
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'models.dart';
import 'safety.dart';
import 'temp_access.dart';
import 'ui.dart';

/// Draws a QR module grid (true = dark) on white with a quiet zone, so any scanner reads it in light or dark theme.
class QrGridView extends StatelessWidget {
  final List<List<bool>> grid;
  final double size;
  const QrGridView(this.grid, {super.key, this.size = 240});
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size, color: const Color(0xFFFFFFFF), padding: EdgeInsets.all(size / (grid.length + 8) * 4),
        child: CustomPaint(painter: _QrPainter(grid), size: Size.infinite),
      );
}

class _QrPainter extends CustomPainter {
  final List<List<bool>> grid;
  _QrPainter(this.grid);
  @override
  void paint(Canvas canvas, Size size) {
    final n = grid.length;
    final cell = size.width / n;
    final p = Paint()..color = const Color(0xFF000000)..isAntiAlias = false;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (grid[y][x]) canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.grid != grid;
}

/// Gives another phone read-only access that ends by itself. Admin on a full phone only (the panel checks again).
class TempAccessPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final String hostHint; // the address this phone uses; offered as the address the other phone should use unless it is a tunnel
  final Guard guard;
  final Future<void> Function() onRevoked;
  const TempAccessPage({super.key, required this.client, required this.serverName, required this.hostHint, required this.guard, required this.onRevoked});
  @override
  State<TempAccessPage> createState() => _TempAccessPageState();
}

class _TempAccessPageState extends State<TempAccessPage> {
  TempOverview? ov;
  TempCreated? made;
  DateTime? _madeAt;
  String? error, note;
  bool loading = true, acting = false, _inflight = false;
  int minutes = 60;
  late final TextEditingController _name = TextEditingController();
  late final TextEditingController _addr = TextEditingController(text: _isLocal(widget.hostHint) ? '' : widget.hostHint);
  Timer? _poll, _tick;
  DateTime _loadedAt = DateTime.now();
  final Map<String, String> _keys = {};

  static bool _isLocal(String h) {
    final x = h.toLowerCase();
    return x.isEmpty || x.startsWith('localhost') || x.startsWith('127.') || x.startsWith('[::1]') || x.startsWith('10.0.2.2');
  }

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load(quiet: true));
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ((ov?.active.isNotEmpty ?? false) || made != null)) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    _name.dispose();
    _addr.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_inflight) return;
    _inflight = true;
    if (!quiet && mounted) setState(() => loading = true);
    try {
      final o = await widget.client.tempAccess();
      if (!mounted) return;
      setState(() {
        ov = o; error = null; loading = false; _loadedAt = DateTime.now();
        if (!o.options.contains(minutes)) minutes = o.options.first;
        // once the other phone has paired the QR is spent: stop showing it
        if (made != null && o.waiting.isEmpty) made = null;
      });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() {
        if (!quiet || ov == null) error = e.oldPanel ? 'This panel does not support temporary access. Update the panel to 6.11.0 or newer.' : e.message;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { if (!quiet || ov == null) error = 'Something unexpected went wrong while loading.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  Future<void> _make() async {
    if (acting) return;
    final word = tempMinutesWord(minutes);
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Give another phone $word of read-only access to ${widget.serverName}?', action: 'Make QR', authReason: 'Give temporary access to ${widget.serverName}',
      needs: (c) => c.tempAccess,
      impacts: [
        'The other phone can view status, services, updates and alerts.',
        'It cannot restart, install, back up or reboot, and cannot approve anything.',
        'The QR works once and for 10 minutes. The $word start when the other phone scans it.',
        'You can end the access at any time. The panel records who made it.',
      ],
    ));
    if (!go || !mounted) return;
    final name = _name.text.trim();
    final addr = _addr.text.trim();
    final kn = 'new:$minutes:$name:$addr';
    final key = _keys[kn] ??= newIdempotencyKey();
    setState(() { acting = true; note = null; });
    String? msg;
    try {
      final r = await widget.client.createTempAccess(key, minutes: minutes, name: name, address: addr);
      _keys.remove(kn);
      if (mounted) setState(() { made = r; _madeAt = DateTime.now(); });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap again to retry; it will not make two codes.';
      } else {
        _keys.remove(kn);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Check the list below before trying again.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    await _load(quiet: true);
  }

  Future<void> _revoke(TempAccess a) async {
    if (acting) return;
    final go = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'End access for ${a.name}?', action: 'End access', destructive: true, authReason: 'End temporary access',
      needs: (c) => c.tempAccess,
      impacts: ['That phone stops working at once.', 'You can make a new QR later.', 'The panel records who ended it.'],
    ));
    if (!go || !mounted) return;
    final kn = 'rev:${a.id}';
    final key = _keys[kn] ??= newIdempotencyKey();
    setState(() { acting = true; note = null; });
    String msg;
    try {
      await widget.client.revokeTempAccess(a.id, key);
      _keys.remove(kn);
      msg = 'Access ended.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap again to retry.';
      } else {
        _keys.remove(kn);
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Pull down to refresh before trying again.';
    }
    if (!mounted) return;
    setState(() { acting = false; note = msg; });
    await _load(quiet: true);
  }

  int _left(int s) => s - DateTime.now().difference(_loadedAt).inSeconds;

  @override
  Widget build(BuildContext context) {
    final o = ov;
    final c = context.c;
    return Scaffold(
      appBar: AppBar(title: Text('Temporary access - ${widget.serverName}', overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text('Let someone look, not touch.', style: TextStyle(color: c.muted, fontSize: 13.5))),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: c.brand)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && o == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (o != null) ...[
            if (made != null) _qrCard(made!),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('New read-only access', style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                for (final m in o.options) ChoiceChip(label: Text(tempMinutesWord(m)), selected: minutes == m, onSelected: acting ? null : (_) => setState(() => minutes = m)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Name (optional)', hintText: 'For example: Kwame on call', counterText: '')),
              const SizedBox(height: 10),
              TextField(controller: _addr, maxLength: 100, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Address the other phone should use', hintText: '192.168.1.5:8443', helperText: 'Leave empty to use the one this phone uses. Not https:// and no path.', counterText: '')),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: acting || o.full ? null : _make, icon: const Icon(Icons.qr_code_2_rounded), label: Text(o.full ? 'Limit reached (${o.max})' : 'Make QR'),
              )),
              const SizedBox(height: 10),
              Text('The other phone can view status, services, updates and alerts. It cannot restart, install, back up or reboot.', style: TextStyle(color: c.muted, fontSize: 12.5)),
              const SizedBox(height: 4),
              Text('Needs admin - fingerprint - logged as phone_pair_started', style: TextStyle(color: c.muted, fontSize: 12.5)),
            ])),
            const SectionTitle('Active'),
            if (o.active.isEmpty && o.waiting.isEmpty) Panel(child: Text('No temporary access right now.', style: TextStyle(color: c.muted))),
            for (final w in o.waiting) Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(padding: const EdgeInsets.all(12), child: Row(children: [
              IconBadge(Icons.hourglass_top_rounded, c.warn, size: 36),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(w.name.isEmpty ? 'Waiting to be scanned' : w.name, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 14)),
                Text('Not scanned yet - ${tempMinutesWord(w.minutes)} once it is', style: TextStyle(color: c.muted, fontSize: 12.5)),
              ])),
              Pill('QR valid ${leftText(_left(w.codeExpiresIn))}', c.warn),
            ]))),
            for (final a in o.active) _activeCard(a),
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('At most ${o.max} at a time. They end by themselves. Pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 12.5))),
          ],
        ]),
      ),
    );
  }

  Widget _qrCard(TempCreated m) {
    final c = context.c;
    final left = m.expiresIn - (_madeAt == null ? 0 : DateTime.now().difference(_madeAt!).inSeconds);
    final gone = left <= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(child: Column(children: [
        Row(children: [
          Expanded(child: Text(m.name.isEmpty ? 'Scan with the other phone' : m.name, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5))),
          Pill('read-only', c.ok),
        ]),
        const SizedBox(height: 12),
        if (gone) Container(width: 240, height: 240, alignment: Alignment.center, decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)), child: Text('This QR has expired.\nMake a new one.', textAlign: TextAlign.center, style: TextStyle(color: c.muted)))
        else QrGridView(m.qr),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: [
          Pill(gone ? 'expired' : 'expires in ${leftText(left)}', gone ? c.muted : c.warn),
          Pill('${tempMinutesWord(m.minutes)} after scanning', c.brand),
        ]),
        const SizedBox(height: 8),
        Text('Open AdminPanel on the other phone and scan this. It works once. Do not share a screenshot.', textAlign: TextAlign.center, style: TextStyle(color: c.muted, fontSize: 12.5)),
        TextButton(onPressed: () => setState(() => made = null), child: const Text('Hide QR')),
      ])),
    );
  }

  Widget _activeCard(TempAccess a) {
    final c = context.c;
    final left = _left(a.secondsLeft);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(padding: const EdgeInsets.all(12), child: Row(children: [
        IconBadge(Icons.visibility_rounded, c.brand, size: 36),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.name, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700, fontSize: 14)),
          Text(left <= 0 ? 'Ended - pull down to refresh' : 'Ends in ${leftText(left)}${a.lastSeen > 0 ? ' - seen ${formatAge(DateTime.now().millisecondsSinceEpoch ~/ 1000 - a.lastSeen)}' : ''}', style: TextStyle(color: c.muted, fontSize: 12.5)),
        ])),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Pill('read-only', c.ok),
          TextButton(onPressed: acting || left <= 0 ? null : () => _revoke(a), child: const Text('Revoke now')),
        ]),
      ])),
    );
  }
}
