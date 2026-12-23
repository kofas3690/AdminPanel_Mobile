import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'models.dart';
import 'ui.dart';

/// The weekly report on the phone (panel 7.9.94, contract section 55; app 0.76.15): what it would say now, and for
/// administrators on a full phone, on or off, the day and hour, and Send now, as on the web's Alerts page.

class WeeklyReport {
  final bool enabled;
  final int day, hour; // day 0 = Monday; server time
  final List<String> days, channels;
  final int? last;
  final String subject, text;
  final List<String> parts; // 0.76.17 (panel 7.9.96): the chosen parts, in order
  final Map<String, String> partNames; // every part: key -> name; empty on older panels (no choice offered)
  const WeeklyReport({required this.enabled, required this.day, required this.hour, this.days = const [], this.channels = const [], this.last,
      this.subject = '', this.text = '', this.parts = const [], this.partNames = const {}});

  static WeeklyReport? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['enabled'] is! bool || d['day'] is! int || d['hour'] is! int) return null;
    List<String> strs(Object? v) => v is List ? v.whereType<String>().toList() : const [];
    final day = (d['day'] as int).clamp(0, 6), hour = (d['hour'] as int).clamp(0, 23);
    return WeeklyReport(enabled: d['enabled'] as bool, day: day, hour: hour, days: strs(d['days']), channels: strs(d['channels']),
        last: d['last'] is int ? d['last'] as int : null, subject: d['subject'] is String ? d['subject'] as String : '',
        text: d['text'] is String ? d['text'] as String : '', parts: strs(d['parts']),
        partNames: d['part_names'] is Map ? {for (final e in (d['part_names'] as Map).entries) if (e.key is String && e.value is String) e.key as String: e.value as String} : const {});
  }

  String dayName(int i) => i >= 0 && i < days.length ? days[i] : const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][i.clamp(0, 6)];

  /// "Fridays at 18:00 (server time)", or "Off"
  String get when => enabled ? '${dayName(day)}s at ${hour.toString().padLeft(2, '0')}:00 (server time)' : 'Off';
}

class WeeklyReportPage extends StatefulWidget {
  final PanelClient client;
  final bool canManage;
  final Future<void> Function() onRevoked;
  final WeeklyReport? initial; // tests
  const WeeklyReportPage({super.key, required this.client, required this.canManage, required this.onRevoked, this.initial});
  @override
  State<WeeklyReportPage> createState() => _WeeklyReportPageState();
}

class _WeeklyReportPageState extends State<WeeklyReportPage> {
  WeeklyReport? r;
  String? error, done;
  bool busy = false;
  String? _sendKey; // one key until a send succeeds: a retry is never a second message

  @override
  void initState() {
    super.initState();
    r = widget.initial;
    if (r == null) _load();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() { busy = true; error = null; done = null; });
    try {
      await f();
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _load() => _run(() async {
        final x = await widget.client.weeklyReport();
        if (mounted) setState(() => r = x);
      });

  Future<void> _save({bool? enabled, int? day, int? hour, List<String>? parts}) {
    final cur = r!;
    return _run(() async {
      final x = await widget.client.setWeeklyReport(enabled ?? cur.enabled, day ?? cur.day, hour ?? cur.hour, newIdempotencyKey(), parts: parts);
      if (mounted) setState(() { r = x; done = x.enabled ? 'Saved: ${x.when}.' : 'The weekly report is off.'; });
    });
  }

  Future<void> _sendNow() => _run(() async {
        final to = await widget.client.sendWeeklyReport(_sendKey ??= newIdempotencyKey());
        _sendKey = null;
        if (mounted) setState(() => done = 'Sent to ${to.join(', ')}.');
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = r;
    final can = widget.canManage && d != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly report')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          Text('One message a week on the alert channels: when the disk would be full, the services holding the most memory and any '
              'that keep growing, the alerts open now, the last backup and whether a restart is waiting.', style: TextStyle(color: c.muted, fontSize: 13)),
          const SizedBox(height: 10),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(done!, color: c.ok)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!)),
          if (d == null && error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (d != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(d.when, style: TextStyle(color: c.ink, fontSize: 16, fontWeight: FontWeight.w800))),
              if (can) Switch(value: d.enabled, onChanged: busy ? null : (v) => _save(enabled: v)),
            ]),
            const SizedBox(height: 4),
            Text(d.channels.isEmpty ? 'No alert channel is switched on yet, so nothing can be sent. Set one up on the web panel\'s Alerts page.'
                : 'Channels: ${d.channels.join(', ')}.${d.last != null ? ' Last sent ${formatWhen(DateTime.fromMillisecondsSinceEpoch(d.last! * 1000))}.' : ' Not sent yet.'}',
                style: TextStyle(color: d.channels.isEmpty ? c.warn : c.muted, fontSize: 12.5)),
            if (can && d.enabled) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DropdownButton<int>(value: d.day, onChanged: busy ? null : (v) { if (v != null) _save(day: v); },
                  items: [for (var i = 0; i < 7; i++) DropdownMenuItem(value: i, child: Text(d.dayName(i)))]),
              DropdownButton<int>(value: d.hour, onChanged: busy ? null : (v) { if (v != null) _save(hour: v); },
                  items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))]),
            ])),
            if (can && d.partNames.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 8, runSpacing: 6, children: [   // 0.76.17
              for (final e in d.partNames.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: d.parts.contains(e.key),
                  onSelected: busy ? null : (on) {
                    final next = [for (final k in d.partNames.keys) if (k == e.key ? on : d.parts.contains(k)) k];
                    _save(parts: next);
                  },
                ),
            ])),
            if (!can && d.partNames.isNotEmpty && d.parts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6),
                child: Text('Parts: ${d.parts.map((p) => d.partNames[p] ?? p).join(', ')}.', style: TextStyle(color: c.muted, fontSize: 12.5))),
            if (can) Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton.tonalIcon(
                onPressed: busy || d.channels.isEmpty ? null : _sendNow, icon: const Icon(Icons.send_rounded, size: 18), label: const Text('Send now'))),
            if (!widget.canManage) Padding(padding: const EdgeInsets.only(top: 6),
                child: Text('An administrator on a full phone, or the web panel, can switch it on and send it.', style: TextStyle(color: c.muted, fontSize: 12.5))),
          ])),
          if (d != null && d.text.isNotEmpty) ...[
            const SectionTitle('What it would say now'),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.code, borderRadius: BorderRadius.circular(14)),
              child: SelectableText(d.text, style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c.ink, height: 1.4)),
            ),
          ],
        ]),
      ),
    );
  }
}
