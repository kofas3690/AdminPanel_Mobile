import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/clock.dart';
import 'package:adminpanel_mobile/models.dart';

/// The clock (panel 6.66.0, app 0.47.0): real answers from the panel's own code, and odd values.
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};

void main() {
  test('a real answer: 5 hours slow, chrony with no usable server', () {
    final h = ClockHealth.tryParse(body('clock_far_666'))!;
    expect(h.available, isTrue);
    expect(h.problem, 'far');
    expect(h.hasProblem, isTrue);
    expect(h.word, 'Wrong');
    expect(h.tone, 'warn');
    expect(h.headline, startsWith('The clock is 5.1 hours behind'));
    expect(h.offsetWords, '5 h 5 min behind the hardware clock');
    expect(h.sourcesWords, '0 of 5 usable');
    expect(h.service, 'chrony');
    expect(h.hint, contains('hwclock --hctosys'));
    expect(h.fromRtcMakesSense, isTrue);
  });

  test('after the fix: synchronized', () {
    final f = ClockFixed.tryParse(body('clock_fix_666'))!;
    expect(f.action, 'from-rtc');
    expect(f.clock.synced, isTrue);
    expect(f.clock.hasProblem, isFalse);
    final ok = ClockHealth.tryParse(body('clock_ok_666'))!;
    expect(ok.word, 'Synchronized');
    expect(ok.tone, 'ok');
    expect(ok.headline, 'The clock is synchronized by chrony');
    expect(ok.fromRtcMakesSense, isFalse);
    expect(ok.offsetWords, 'The same as the hardware clock');
  });

  test('other states', () {
    expect(ClockHealth.tryParse(env({'available': false}))!.headline, contains('cannot tell'));
    expect(ClockHealth.tryParse(env({'available': true, 'ntp': true, 'synced': false}))!.word, 'Not synchronized yet');
    expect(ClockHealth.tryParse(env({'available': true, 'ntp': false, 'problem': 'off', 'title': 'Network time is off'}))!.word, 'Network time off');
    expect(ClockHealth.tryParse(env({'available': true, 'rtc_offset': 90}))!.offsetWords, '90 s ahead of the hardware clock');
  });

  test('odd values are left out, never invented', () {
    expect(ClockHealth.tryParse(env({'synced': true})), isNull);
    expect(ClockHealth.tryParse({'ok': false}), isNull);
    final h = ClockHealth.tryParse(env({'available': true, 'problem': 'melted', 'service': 'rm -rf', 'rtc_offset': '5', 'sources': {'usable': 7, 'total': 2}}))!;
    expect(h.problem, '');
    expect(h.service, '');
    expect(h.rtcOffset, isNull);
    expect(h.sourcesWords, isNull);
    expect(ClockFixed.tryParse(env({'action': 'reboot', 'clock': {'available': true}})), isNull);
  });

  test('the clock alerts and the capability', () {
    expect(isClockEvent('clock_wrong') && isClockEvent('clock_ntp_off') && isClockEvent('clock_unsynced'), isTrue);
    expect(isClockEvent('apt_held'), isFalse);
    // the shape a 6.66.0 panel sends (the capabilities_* fixtures stay as recorded from older panels)
    final caps = Capabilities.tryParse(env({'capabilities': {'view': true, 'clock_fix': true}, 'features': {'clock': true}}))!;
    expect(caps.clockFix, isTrue);
    expect(caps.feature('clock'), isTrue);
    expect(Capabilities.tryParse(env({'capabilities': {'view': true}, 'features': {}}))!.clockFix, isFalse);
    expect(Capabilities.tryParse(body('capabilities_operator_phone'))!.feature('clock'), isFalse); // an older panel
  });
}
