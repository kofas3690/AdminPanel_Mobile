import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/approvals.dart';
import 'package:adminpanel_mobile/models.dart';

/// Answers produced by the panel's own 6.10.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  group('approvals overview', () {
    test('nothing pending, policy off', () {
      final o = ApprovalsOverview.tryParse(body('approvals_empty'))!;
      expect(o.pending, isEmpty);
      expect(o.recent, isEmpty);
      expect(o.requireUpdates, isFalse);
      expect(o.requireBackup, isFalse);
      expect(o.ttlSeconds, 600);
    });

    test('a pending request seen by the second administrator', () {
      final o = ApprovalsOverview.tryParse(body('approvals_pending_admin'))!;
      expect(o.pending.length, 1);
      final a = o.pending.first;
      expect(a.pending, isTrue);
      expect(a.action, 'reboot');
      expect(a.requester, 'ops');
      expect(a.canApprove, isTrue);
      expect(a.canCancel, isFalse);
      expect(a.mine, isFalse);
      expect(a.secondsLeft, inInclusiveRange(1, 600));
    });

    test('a single request answer parses as an approval', () {
      final a = Approval.tryParse(envelopeData(body('approvals_requested')))!;
      expect(a.mine, isTrue);
      expect(a.canCancel, isTrue);
      expect(a.canApprove, isFalse);
      expect(a.note, 'after kernel update');
      final done = Approval.tryParse(envelopeData(body('approvals_approved')))!;
      expect(done.state, 'done');
      expect(done.decider, 'boss');
      expect(done.pending, isFalse);
    });

    test('policy answer is not an overview, errors are not approvals', () {
      expect(ApprovalsOverview.tryParse(body('approvals_policy_set')), isNull);
      expect(Approval.tryParse(body('approvals_own_403')), isNull);
      expect(Approval.tryParse(body('approvals_failed_409')), isNull);
    });

    test('junk and unknown values are tolerated, lists are bounded', () {
      final many = [for (var i = 0; i < 80; i++) {'id': i, 'action': 'reboot', 'state': 'pending', 'created': 1, 'expires': 2}];
      final o = ApprovalsOverview.tryParse(env({'pending': [...many, 'x', null, {'id': 'a'}], 'recent': 'nope', 'policy': 'nope'}))!;
      expect(o.pending.length, maxApprovals);
      expect(o.recent, isEmpty);
      expect(o.requireBackup, isFalse);
      final odd = Approval.tryParse({'id': 1, 'action': 'new_thing', 'state': 'weird', 'created': 1, 'expires': 2})!;
      expect(odd.label, 'new_thing');
      expect(odd.pending, isFalse); // an unknown state is never treated as pending
      expect(approvalStateWord('weird'), 'weird');
      expect(approvalActionWord('new_thing'), 'new_thing');
    });

    test('not an answer at all', () {
      expect(ApprovalsOverview.tryParse('<html>'), isNull);
      expect(ApprovalsOverview.tryParse({'ok': false}), isNull);
      expect(ApprovalsOverview.tryParse(env({'items': []})), isNull);
    });
  });

  test('leftText', () {
    expect(leftText(0), 'now');
    expect(leftText(-5), 'now');
    expect(leftText(45), '45 s');
    expect(leftText(420), '7 min');
    expect(leftText(61 * 60), '61 min');
  });

  group('capabilities', () {
    test('approval flags are read, and absent on an older panel', () {
      final c = Capabilities.tryParse({'ok': true, 'data': {'capabilities': {'view': true, 'approval_request': true, 'approval_decide': false, 'approval_needed_updates': true}, 'features': {'approvals': true}}})!;
      expect(c.approvalRequest, isTrue);
      expect(c.approvalDecide, isFalse);
      expect(c.approvalNeededUpdates, isTrue);
      expect(c.approvalNeededBackup, isFalse);
      expect(c.feature('approvals'), isTrue);
      final old = Capabilities.tryParse({'ok': true, 'data': {'capabilities': {'view': true}}})!;
      expect(old.approvalRequest, isFalse);
      expect(old.feature('approvals'), isFalse);
    });
  });
}
