import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'backups.dart' show newIdempotencyKey;
import 'models.dart';
import 'panel_port.dart' show agoText;
import 'ui.dart';

/// Where the phone's account has signed in to the web panel from (panel 7.9.89, contract section 54; app 0.76.6): the
/// addresses and browsers it knows, each with when it was first and last seen. Forget one (a lost laptop, an old
/// office), and the next sign-in from it gets a notice again, with Not me. Any phone of the account may, also a
/// look-only one: it only makes the notices more watchful.

class KnownItem {
  final String value;
  final int first, last;
  const KnownItem(this.value, this.first, this.last);
  static KnownItem? tryParse(Object? j) {
    if (j is! Map || j['value'] is! String) return null;
    final f = j['first'] is int ? j['first'] as int : 0;
    return KnownItem(j['value'] as String, f, j['last'] is int ? j['last'] as int : f);
  }
}

/// One sign-in to the web panel (panel 7.9.95; app 0.76.16).
class RecentSignin {
  final int t;
  final String ip, browser, session; // session: active (still signed in), ended
  final String? id; // 0.76.18 (panel 7.9.97): an active session's id, to end it
  final bool newAddress, newBrowser, first, recovery;
  const RecentSignin({required this.t, this.ip = '', this.browser = '', this.session = 'ended', this.newAddress = false, this.newBrowser = false,
      this.first = false, this.recovery = false, this.id});

  static RecentSignin? tryParse(Object? j) {
    if (j is! Map || j['t'] is! int) return null;
    String s(Object? v) => v is String ? v : '';
    return RecentSignin(t: j['t'] as int, ip: s(j['ip']), browser: s(j['browser']), session: s(j['session']).isEmpty ? 'ended' : s(j['session']),
        newAddress: j['new_address'] == true, newBrowser: j['new_browser'] == true, first: j['first'] == true, recovery: j['recovery'] == true,
        id: j['id'] is String && RegExp(r'^[0-9a-f]{16}$').hasMatch(j['id'] as String) ? j['id'] as String : null);
  }

  /// "new address, new browser", "recovery code", "first sign-in" or ''
  String get notes => [if (first) 'first sign-in', if (newAddress) 'new address', if (newBrowser) 'new browser', if (recovery) 'recovery code'].join(', ');
  bool get unusual => !first && (newAddress || newBrowser || recovery);
}

/// Failed sign-in tries from one place (panel 7.9.99; app 0.76.19): an hour's tries from the same address and browser.
class FailedSignin {
  final int first, last, count;
  final String ip, browser, kind; // kind: password (wrong password), code (right password, wrong code)
  final bool locked;
  const FailedSignin({required this.first, required this.last, this.count = 1, this.ip = '', this.browser = '', this.kind = 'password', this.locked = false});

  static FailedSignin? tryParse(Object? j) {
    if (j is! Map || j['last'] is! int) return null;
    String s(Object? v) => v is String ? v : '';
    final last = j['last'] as int;
    return FailedSignin(first: j['first'] is int ? j['first'] as int : last, last: last, count: j['count'] is int ? j['count'] as int : 1,
        ip: s(j['ip']), browser: s(j['browser']), kind: s(j['kind']) == 'code' ? 'code' : 'password', locked: j['locked'] == true);
  }

  /// The password was right: someone has it.
  bool get passwordKnown => kind == 'code';
  String get what => '${passwordKnown ? 'Right password, wrong code' : 'Wrong password'}${count > 1 ? ' ×$count' : ''}${locked ? ', locked out' : ''}';
}

class KnownSignins {
  final String user;
  final List<KnownItem> addresses, browsers;
  final List<String>? accounts; // 0.76.14 (panel 7.9.92): whose lists this administrator may open; null for others
  final List<RecentSignin> recent; // 0.76.16 (panel 7.9.95): the newest sign-ins
  final List<FailedSignin> failed; // 0.76.19 (panel 7.9.99): failed tries, newest first
  const KnownSignins({required this.user, this.addresses = const [], this.browsers = const [], this.accounts, this.recent = const [], this.failed = const []});

  /// Someone got the password right but not the code.
  bool get passwordKnown => failed.any((f) => f.passwordKnown);

  static KnownSignins? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || d['user'] is! String) return null;
    List<KnownItem> list(Object? v) => v is List ? v.map(KnownItem.tryParse).whereType<KnownItem>().toList() : const [];
    final acc = d['accounts'];
    return KnownSignins(user: d['user'] as String, addresses: list(d['addresses']), browsers: list(d['browsers']),
        accounts: acc is List ? acc.whereType<String>().toList() : null,
        recent: d['recent'] is List ? (d['recent'] as List).map(RecentSignin.tryParse).whereType<RecentSignin>().toList() : const [],
        failed: d['failed'] is List ? (d['failed'] as List).map(FailedSignin.tryParse).whereType<FailedSignin>().toList() : const []);
  }

  bool get isEmpty => addresses.isEmpty && browsers.isEmpty;
}

/// 0.76.20 (panel 7.9.101): the alert "Someone has the password of <account>": the right password with a wrong code.
bool isPasswordKnownEvent(String type) => type == 'signin_password_known';

/// Whose sign-ins the alert opens: null for this phone's own account (or when this phone may not open another's),
/// the account's name for an administrator's phone looking at someone else's.
String? passwordKnownAccount(AppEvent e, {required String me, required bool canAny}) {
  final p = e.params['user'];
  final who = p is String && p.isNotEmpty ? p : (e.targetName ?? '');
  if (who.isEmpty || who == me || !canAny) return null;
  return who.length > 64 ? who.substring(0, 64) : who;
}

class SigninKnownPage extends StatefulWidget {
  final PanelClient client;
  final String serverName;
  final Future<void> Function() onRevoked;
  final KnownSignins? initial; // tests
  final String? account; // 0.76.20: open another account's lists (an administrator, from a "Someone has the password" alert)
  const SigninKnownPage({super.key, required this.client, required this.serverName, required this.onRevoked, this.initial, this.account});
  @override
  State<SigninKnownPage> createState() => _SigninKnownPageState();
}

class _SigninKnownPageState extends State<SigninKnownPage> {
  KnownSignins? k;
  String? error, done;
  bool busy = false;
  String? account; // 0.76.14: another account an administrator opened; null: this phone's own

  @override
  void initState() {
    super.initState();
    account = widget.account;
    k = widget.initial;
    if (k == null) _load();
  }

  Future<void> _load() async {
    try {
      final x = await widget.client.knownSignins(account: account);
      if (mounted) setState(() { k = x; error = null; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    }
  }

  Future<void> _forget(String kind, KnownItem it) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Forget ${it.value}${account != null ? ' for $account' : ''}?'),
      content: Text('The next sign-in to ${widget.serverName} from this $kind counts as new: you get a notice, '
          'and paired phones get Not me. Nothing is signed out.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Forget')),
      ],
    ));
    if (ok != true || !mounted) return;
    setState(() { busy = true; error = null; done = null; });
    try {
      final x = await widget.client.forgetKnownSignin(kind, it.value, newIdempotencyKey(), account: account);
      if (mounted) setState(() { k = x; done = 'Forgotten: ${it.value}'; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
      if (e.status == 404) await _load();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// 0.76.18: end a session that is still signed in (that browser is signed out at once).
  Future<void> _end(RecentSignin s) async {
    final who = account ?? k?.user ?? '';
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('End this session?'),
      content: Text('${s.browser.isEmpty ? 'The browser' : s.browser} at ${s.ip} is signed out of ${widget.serverName} at once'
          '${who.isNotEmpty ? ' ($who)' : ''}. If you do not know it, change the password too.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('End it')),
      ],
    ));
    if (ok != true || !mounted) return;
    setState(() { busy = true; error = null; done = null; });
    try {
      final x = await widget.client.endSignin(s.id!, newIdempotencyKey(), account: account);
      if (mounted) setState(() { k = x; done = 'Session ended: ${s.browser} at ${s.ip}.'; });
    } on ApiError catch (e) {
      if (e.unauthorised) { await widget.onRevoked(); return; }
      if (mounted) setState(() => error = e.message);
      if (e.status == 404) await _load();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _row(String kind, KnownItem it) {
    final c = context.c;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(kind == 'address' ? Icons.public_rounded : Icons.devices_rounded, color: c.muted),
      title: Text(it.value, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('Last ${agoText(it.last)} · first ${formatWhen(DateTime.fromMillisecondsSinceEpoch(it.first * 1000))}',
          style: TextStyle(color: c.muted, fontSize: 12.5)),
      trailing: TextButton(onPressed: busy ? null : () => _forget(kind, it), child: const Text('Forget')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = k;
    return Scaffold(
      appBar: AppBar(title: Text(account == null ? 'Where I signed in from' : 'Where $account signed in from')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          Text('The addresses and browsers ${d?.user ?? 'your account'} has signed in to the web panel from. A sign-in from one '
              'not in these lists gets a notice, with Not me. Forget one you no longer use, such as a lost laptop.',
              style: TextStyle(color: c.muted, fontSize: 13)),
          if (d != null && d.accounts != null && d.accounts!.length > 1) Padding(   // 0.76.14: an administrator opens another person's lists
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Text('Account', style: TextStyle(color: c.muted)),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: d.accounts!.contains(d.user) ? d.user : null,
                items: [for (final a in d.accounts!) DropdownMenuItem(value: a, child: Text(a))],
                onChanged: busy ? null : (v) {
                  if (v == null || v == d.user) return;
                  setState(() { account = v; k = null; done = null; error = null; });
                  _load();
                },
              ),
            ]),
          ),
          const SizedBox(height: 8),
          if (done != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(done!, color: c.ok)),
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!)),
          if (d == null && error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (d != null && d.isEmpty) Panel(child: Text('Nothing learned yet: the next sign-in is remembered.', style: TextStyle(color: c.muted))),
          if (d != null && d.addresses.isNotEmpty) ...[
            const SectionTitle('Addresses'),
            Panel(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Column(children: [for (final a in d.addresses) _row('address', a)])),
          ],
          if (d != null && d.browsers.isNotEmpty) ...[
            const SectionTitle('Browsers'),
            Panel(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Column(children: [for (final b in d.browsers) _row('browser', b)])),
          ],
          if (d != null && d.failed.isNotEmpty) ...[       // 0.76.19: failed attempts
            const SectionTitle('Failed attempts'),
            if (d.passwordKnown)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice('Someone got the password right but not the code. Change the password '
                  'on the web panel (Panel access).', color: c.bad)),
            Panel(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Column(children: [
              for (final f in d.failed)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(f.passwordKnown ? Icons.lock_open_rounded : Icons.block_rounded, color: f.passwordKnown ? c.bad : f.locked ? c.warn : c.muted, size: 20),
                  title: Text('${formatWhen(DateTime.fromMillisecondsSinceEpoch(f.last * 1000))} · ${f.ip}', style: TextStyle(color: c.ink, fontSize: 14)),
                  subtitle: Text('${f.what} · ${f.browser.isEmpty ? 'unknown browser' : f.browser}',
                      style: TextStyle(color: f.passwordKnown ? c.bad : f.locked ? c.warn : c.muted, fontSize: 12.5)),
                ),
            ])),
          ],
          if (d != null && d.recent.isNotEmpty) ...[       // 0.76.16
            const SectionTitle('Recent sign-ins'),
            Panel(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Column(children: [
              for (final s in d.recent)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(s.session == 'active' ? Icons.login_rounded : Icons.history_rounded, color: s.unusual ? c.warn : c.muted, size: 20),
                  title: Text('${formatWhen(DateTime.fromMillisecondsSinceEpoch(s.t * 1000))} · ${s.ip}', style: TextStyle(color: c.ink, fontSize: 14)),
                  subtitle: Text([s.browser.isEmpty ? 'unknown browser' : s.browser, if (s.notes.isNotEmpty) s.notes, s.session == 'active' ? 'still signed in' : 'ended'].join(' · '),
                      style: TextStyle(color: s.unusual ? c.warn : c.muted, fontSize: 12.5)),
                  trailing: s.session == 'active' && s.id != null ? TextButton(onPressed: busy ? null : () => _end(s), child: const Text('End it')) : null,
                ),
            ])),
          ],
        ]),
      ),
    );
  }
}
