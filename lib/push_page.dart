import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'notify.dart' show isIOS;
import 'push.dart';
import 'ui.dart';

/// Push alerts: alerts reach this phone at once through the free ntfy app, even when AdminPanel is closed.
/// The panel does the sending (set up on its web Alerts page); this screen only shows how to subscribe and sends a test.
class PushPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  const PushPage({super.key, required this.client, required this.serverName, required this.onRevoked});
  @override
  State<PushPage> createState() => _PushPageState();
}

class _PushPageState extends State<PushPage> {
  PushInfo? info;
  String? error, note;
  bool loading = true, busy = false, show = false, _inflight = false;
  String? _testKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_inflight) return;
    _inflight = true;
    if (mounted) setState(() => loading = true);
    try {
      final i = await widget.client.pushInfo();
      if (!mounted) return;
      setState(() { info = i; error = null; loading = false; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (!mounted) return;
      setState(() { error = e.oldPanel ? 'This panel does not support push alerts. Update the panel to 6.12.0 or newer.' : e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'Something unexpected went wrong while loading.'; loading = false; });
    } finally {
      _inflight = false;
    }
  }

  Future<void> _copy(String what, String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => note = '$what copied.');
    } catch (_) {
      if (mounted) setState(() => note = 'Could not copy.');
    }
  }

  /// iPhone: the ntfy app does not open ntfy:// links there, so copy the topic and show the steps instead (0.38.2).
  Future<void> _copyForIos(PushInfo i) async {
    try {
      await Clipboard.setData(ClipboardData(text: i.topic));
    } catch (_) {
      if (mounted) setState(() => note = 'Could not copy the topic. Use Show topic and type it into the ntfy app.');
      return;
    }
    if (mounted) setState(() => note = 'Topic copied. Now, in the ntfy app:\n${_numbered(i.manualSteps)}');
  }

  static String _numbered(List<String> s) => [for (var n = 0; n < s.length; n++) '${n + 1}. ${s[n]}'].join('\n');

  Future<void> _open(PushInfo i) async {
    String msg;
    try {
      final ok = i.link.isNotEmpty && await launchUrl(Uri.parse(i.link), mode: LaunchMode.externalApplication);
      msg = ok ? 'Opened the ntfy app. Confirm the subscription there.' : 'The ntfy app did not open. Install it first, then press this again, or press Copy topic and add it in the app by hand:\n${_numbered(i.manualSteps)}';
    } catch (_) {
      msg = 'The ntfy app did not open. Install it first, then press this again, or press Copy topic and add it in the app by hand:\n${_numbered(i.manualSteps)}';
    }
    if (mounted) setState(() => note = msg);
  }

  Future<void> _test() async {
    if (busy) return;
    final key = _testKey ??= newIdempotencyKey();
    setState(() { busy = true; note = null; });
    String msg;
    try {
      await widget.client.sendPushTest(key);
      _testKey = null;
      msg = 'Test sent. It should appear in the ntfy app within a few seconds.';
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (e.status == 0) {
        msg = '${e.message} Tap again to retry.';
      } else {
        _testKey = null;
        msg = e.message;
      }
    } catch (_) {
      msg = 'Something unexpected went wrong. Try again.';
    }
    if (!mounted) return;
    setState(() { busy = false; note = msg; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final i = info;
    return Scaffold(
      appBar: plainBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          const PageHeading('Push alerts', subtitle: 'Alerts the moment they happen.'),
          if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(note!, color: c.brand)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(error!)),
          if (loading && i == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (i != null && !i.configured) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Not set up on ${widget.serverName}', style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5))),
              Pill('off', c.muted),
            ]),
            const SizedBox(height: 10),
            Text('Push is set up on the panel, not in this app. Open the panel in a browser, go to Alerts, find "Push to the phone (ntfy)", press Make a topic, switch it on and save. Then come back here and pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 13.5, height: 1.35)),
          ])),
          if (i != null && i.configured) ...[
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(widget.serverName, style: TextStyle(color: c.ink, fontWeight: FontWeight.w800, fontSize: 15.5))),
                Pill(i.enabled ? 'on' : 'saved, switched off', i.enabled ? c.ok : c.warn),
              ]),
              const SizedBox(height: 12),
              _row('Server', i.server, c),
              const SizedBox(height: 8),
              _row('Topic', show ? i.topic : i.topicShort, c, mono: true),
              if (i.hasToken) ...[const SizedBox(height: 8), _row('Access token', 'saved on the panel (enter it in the ntfy app if the server asks)', c)],
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton.icon(onPressed: () => setState(() => show = !show), icon: Icon(show ? Icons.visibility_off_rounded : Icons.visibility_rounded), label: Text(show ? 'Hide topic' : 'Show topic')),
                OutlinedButton.icon(onPressed: () => _copy('Topic', i.topic), icon: const Icon(Icons.copy_rounded), label: const Text('Copy topic')),
                OutlinedButton.icon(onPressed: () => _copy('Server', i.server), icon: const Icon(Icons.dns_rounded), label: const Text('Copy server')),
              ]),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: isIOS
                  ? FilledButton.icon(onPressed: i.topic.isEmpty ? null : () => _copyForIos(i), icon: const Icon(Icons.copy_rounded), label: const Text('Copy topic for the ntfy app'))
                  : FilledButton.icon(onPressed: i.link.isEmpty ? null : () => _open(i), icon: const Icon(Icons.notifications_active_rounded), label: const Text('Subscribe in the ntfy app'))),
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : _test, icon: const Icon(Icons.send_rounded), label: Text(busy ? 'Sending...' : 'Send a test message'))),
            ])),
            const SectionTitle('How it works'),
            Panel(child: Text('${isIOS ? '1. Install the free ntfy app (App Store).\n2. Press "Copy topic for the ntfy app", then add it in the ntfy app: tap +, paste the topic${i.defaultServer ? '' : ', switch on "Use another server" and enter the server above'}, tap Subscribe.' : '1. Install the free ntfy app (Google Play or F-Droid).\n2. Press "Subscribe in the ntfy app" and confirm. If it does not open, copy the topic and add it in the app with the server above.'}\n3. Press "Send a test message". It should appear on this phone within seconds.\n\nAnyone who knows the topic can read your alerts, so do not share it. To change it, make a new topic on the panel\'s Alerts page.', style: TextStyle(color: c.muted, fontSize: 13.5, height: 1.4))),
          ],
          Padding(padding: const EdgeInsets.only(top: 12), child: Text('Needs admin on a full phone - logged as push_view. Pull down to refresh.', style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
      ),
    );
  }

  Widget _row(String k, String v, AppColors c, {bool mono = false}) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 96, child: Text(k, style: TextStyle(color: c.muted, fontSize: 13))),
        Expanded(child: Text(v, style: TextStyle(color: c.ink, fontSize: 13.5, fontWeight: FontWeight.w600, fontFamily: mono ? 'monospace' : null))),
      ]);
}
