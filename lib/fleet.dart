import 'api.dart';
import 'fleet_schedule.dart';
import 'health.dart';
import 'panel_update.dart';
import 'profiles.dart';

/// Asks one server for its summary and works out its health. Never throws: a failure is an entry with a [FleetEntry.problem].
Future<FleetEntry> loadFleetEntry(ServerProfile s) async {
  if (s.revoked) return FleetEntry(s, problem: 'revoked');
  final c = PanelClient(s.pairing.host, s.pairing.fingerprint, token: s.pairing.token);
  try {
    final d = await c.summary();
    PanelUpdate? u;
    try {
      u = await c.panelUpdate().timeout(const Duration(seconds: 8)); // panel 6.51.0 or newer; older ones: no version shown
    } catch (_) {}
    FleetSchedule? sch;
    try {
      sch = await c.fleetSchedule().timeout(const Duration(seconds: 8)); // panel 6.64.0 or newer
    } catch (_) {}
    return FleetEntry(s, summary: d, health: healthScore(d), update: u, schedule: sch);
  } on ApiError catch (e) {
    return FleetEntry(s, problem: e.unauthorised ? 'revoked' : 'offline');
  } catch (_) {
    return FleetEntry(s, problem: 'offline');
  } finally {
    c.close();
  }
}

/// Every server at once; one that fails or is slow never holds up the others.
Future<List<FleetEntry>> loadFleet(List<ServerProfile> servers) async {
  try {
    return await Future.wait([for (final s in servers) loadFleetEntry(s)]);
  } catch (_) {
    return [for (final s in servers) FleetEntry(s, problem: 'offline')];
  }
}
