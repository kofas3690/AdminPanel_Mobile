import 'models.dart';

/// Two-person approval (panel 6.10.0, contract section 15). Tolerant parsers: an odd field is "unknown", never invented.
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;

const maxApprovals = 50; // the panel sends a handful; this only bounds a misbehaving server

/// The things that can be requested (a fixed list on the panel too). `poweroff` needs panel 6.93.0 (`features.power`).
const approvalActionNames = ['reboot', 'poweroff', 'updates_install', 'backup_run'];

class Approval {
  final int id;
  final String action, label, state; // state: pending | done | failed | rejected | cancelled | expired (anything else is shown as-is, never as pending)
  final String note, requester, result;
  final String? decider;
  final int created, expires;
  final int? secondsLeft, decided;
  final bool mine, canApprove, canCancel;
  const Approval({
    required this.id, required this.action, required this.label, required this.state, required this.requester, required this.created, required this.expires,
    this.note = '', this.result = '', this.decider, this.secondsLeft, this.decided, this.mine = false, this.canApprove = false, this.canCancel = false,
  });

  bool get pending => state == 'pending';

  static Approval? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _i(j['id']), created = _i(j['created']), expires = _i(j['expires']);
    if (id == null || created == null || expires == null || j['state'] is! String || j['action'] is! String) return null;
    return Approval(
      id: id, action: j['action'] as String, label: _s(j['label']) ?? j['action'] as String, state: j['state'] as String,
      requester: _s(j['requester']) ?? '', created: created, expires: expires, note: _s(j['note']) ?? '', result: _s(j['result']) ?? '',
      decider: _s(j['decider']), secondsLeft: _i(j['seconds_left']), decided: _i(j['decided']),
      mine: j['mine'] == true, canApprove: j['can_approve'] == true, canCancel: j['can_cancel'] == true,
    );
  }
}

class ApprovalsOverview {
  final List<Approval> pending, recent;
  final bool requireUpdates, requireBackup; // the policy: phones may only do these through an approval
  final int ttlSeconds;
  const ApprovalsOverview({this.pending = const [], this.recent = const [], this.requireUpdates = false, this.requireBackup = false, this.ttlSeconds = 600});

  static List<Approval> _list(Object? v) {
    final out = <Approval>[];
    if (v is List) {
      for (final e in v) {
        final a = Approval.tryParse(e);
        if (a != null) out.add(a);
        if (out.length >= maxApprovals) break;
      }
    }
    return out;
  }

  static ApprovalsOverview? tryParse(Object? json) {
    final d = envelopeData(json);
    if (d == null || !d.containsKey('pending')) return null;
    final p = d['policy'] is Map ? d['policy'] as Map : const {};
    return ApprovalsOverview(
      pending: _list(d['pending']), recent: _list(d['recent']),
      requireUpdates: p['updates_install'] == true, requireBackup: p['backup_run'] == true, ttlSeconds: _i(d['ttl_seconds']) ?? 600,
    );
  }
}

/// "Waiting", "Done" ... in the words the screen shows.
String approvalStateWord(String s) => switch (s) {
      'pending' => 'Pending',
      'done' => 'Done',
      'failed' => 'Failed',
      'rejected' => 'Rejected',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      _ => s,
    };

String approvalActionWord(String a) => switch (a) {
      'reboot' => 'Reboot',
      'poweroff' => 'Shut down',
      'updates_install' => 'Install updates',
      'backup_run' => 'Run a backup',
      _ => a,
    };

/// "7 min", "45 s", "-" (nothing left) for a countdown.
String leftText(int seconds) => seconds <= 0 ? 'now' : seconds < 90 ? '$seconds s' : '${(seconds / 60).ceil()} min';
