import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';

/// Panel 7.9.87: a service that holds much of the memory, or keeps growing (app 0.76.4). The events are real answers
/// from the panel's own code (tests/test_service_memory.py).
List<AppEvent> events() {
  final j = jsonDecode(File('test/fixtures/service_memory_events_787.json').readAsStringSync()) as Map;
  final list = ((j['body'] as Map)['data'] as Map)['events'] as List;
  return [for (final e in list) AppEvent.tryParse(e)!];
}

void main() {
  test('the memory events of a service', () {
    expect(isServiceMemoryEvent('service_memory_high'), isTrue);
    expect(isServiceMemoryEvent('service_memory_normal'), isTrue);
    expect(isServiceMemoryEvent('memory_high'), isFalse);
    expect(isServiceMemoryEvent('service_failed'), isFalse);
  });

  test('they open the service, where it can be restarted', () {
    final ev = events();
    expect(ev.first.type, 'service_memory_high');
    expect(ev.first.severity, 'critical');
    expect(ev.first.title, 'polkit.service uses 6.1 GB of memory (76%)');
    expect(ev.last.type, 'service_memory_normal');
    expect(ev.last.severity, 'ok');
    for (final e in ev) {
      expect(isServiceMemoryEvent(e.type), isTrue);
      expect(e.screen, 'service');
      expect(e.params['name'], 'polkit.service');
      expect(e.targetName, 'polkit.service');
    }
  });
}
