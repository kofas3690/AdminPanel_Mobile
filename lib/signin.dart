import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'confirm.dart';
import 'safety.dart' show Guard;
import 'models.dart';
import 'ui.dart';

/// New sign-in alerts (panel 7.9.77, contract section 51; app 0.75.5): a sign-in to the web panel from an address or a
/// browser the account has not used before. The alert opens this sheet: who, from where, with which browser, and
/// "Not me", which signs that session out at once. The password is changed on the web panel.

bool isSigninEvent(String type) => type == 'signin_new';

String _s(Object? v, int n) => v is String ? (v.length > n ? v.substring(0, n) : v) : '';

/// What the alert says about the sign-in, from its deep link.
class SigninInfo {
  final String account, ip, device, session;
  const SigninInfo(this.account, this.ip, this.device, this.session);
  static SigninInfo of(AppEvent e) => SigninInfo(_s(e.params['user'], 64).isNotEmpty ? _s(e.params['user'], 64) : (e.targetName ?? ''),
      _s(e.params['ip'], 64), _s(e.params['device'], 40), RegExp(r'^[0-9a-f]{16}$').hasMatch(_s(e.params['session'], 16)) ? _s(e.params['session'], 16) : '');
}

/// The panel's answer to Not me.
class NotMeResult {
  final bool ended;
  final String account, next;
  const NotMeResult(this.ended, this.account, this.next);
  static NotMeResult? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['ended'] is! bool) return null;
    return NotMeResult(d['ended'] as bool, _s(d['account'], 64), _s(d['next'], 300));
  }

  String get words => ended
      ? 'Signed out. ${next.isEmpty ? 'Change the password of $account on the web panel now.' : next}'
      : 'That sign-in had already ended. ${next.isEmpty ? '' : next}';
}

/// [mine]: the alert is about this phone's own account. [canAny]: this phone may end other accounts' sign-ins.
class SigninSheet extends StatefulWidget {
  final PanelClient client;
  final AppEvent event;
  final Guard guard;
  final bool mine, canAny;
  final Future<void> Function() onRevoked;
  const SigninSheet({super.key, required this.client, required this.event, required this.guard, required this.mine, required this.canAny, required this.onRevoked});
  @override
  State<SigninSheet> createState() => _SigninSheetState();
}

class _SigninSheetState extends State<SigninSheet> {
  bool busy = false;
  String? done, error;
  final String _key = newIdempotencyKey();   // one key for this sheet: a retry after a lost answer is not a second action

  Future<void> _notMe() async {
    final i = SigninInfo.of(widget.event);
    final ok = await confirmAction(context, widget.guard, ConfirmSpec(
      title: 'Sign this session out?',
      action: 'Sign it out',
      destructive: true,
      authReason: 'End a sign-in to ${i.account}',
      impacts: [
        'The browser that signed in to ${i.account}${i.ip.isEmpty ? '' : ' from ${i.ip}'} is signed out at once.',
        'Other sessions of ${i.account} keep working.',
        'Then change the password and the recovery codes on the web panel, in case someone else knows them.',
      ],
    ));
    if (!ok || !mounted) return;
    setState(() { busy = true; error = null; });
    try {
      final r = await widget.client.notMe(widget.event.id, _key);
      if (mounted) setState(() => done = r.words);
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
    final e = widget.event, i = SigninInfo.of(e);
    final may = i.session.isNotEmpty && (widget.mine || widget.canAny);
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 90, child: Text(k, style: TextStyle(color: c.muted, fontSize: 13))),
            Expanded(child: Text(v, style: TextStyle(color: c.ink, fontSize: 14, fontWeight: FontWeight.w600))),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(Icons.login_rounded, c.warn, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(e.title, style: TextStyle(color: c.ink, fontSize: 18, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 14),
        row('Account', i.account),
        if (i.ip.isNotEmpty) row('Address', i.ip),
        if (i.device.isNotEmpty) row('Browser', i.device),
        if (e.created > 0) row('When', formatWhen(DateTime.fromMillisecondsSinceEpoch(e.created * 1000))),
        if (e.detail.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(e.detail, style: TextStyle(color: c.muted, fontSize: 13, height: 1.35))),
        const SizedBox(height: 14),
        if (done != null) Notice(done!, color: c.ok)
        else if (error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Notice(error!)),
        if (done == null && may)
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: busy ? null : _notMe,
            style: FilledButton.styleFrom(backgroundColor: c.bad),
            icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.logout_rounded),
            label: const Text('Not me: sign it out'),
          )),
        if (done == null && !may)
          Text(i.session.isEmpty ? 'This panel did not say which session it was. End it on the web panel\'s Security page.'
                  : 'Only ${i.account}\'s phones, or an administrator on a full phone, can sign this out.',
              style: TextStyle(color: c.muted, fontSize: 13)),
        if (done == null && may) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Was it you? Then there is nothing to do.', style: TextStyle(color: c.muted, fontSize: 12.5))),
      ]),
    );
  }
}
