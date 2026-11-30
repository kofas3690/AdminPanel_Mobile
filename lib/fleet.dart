import 'api.dart';
import 'clock.dart';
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
    // The extras are asked at the same time (app 0.48.0), so a slow one costs 8 seconds at most, not 8 each.
    Future<T?> opt<T>(Future<T> f) async {
      try {
        return await f.timeout(const Duration(seconds: 8));
      } catch (_) {
        return null;
      }
    }
    final t0 = DateTime.now().millisecondsSinceEpoch;
    final uF = opt(c.panelUpdate()); // panel 6.51.0 or newer; older ones: no version shown
    final schF = opt(c.fleetSchedule()); // panel 6.64.0 or newer
    final clkF = opt(c.clock()); // panel 6.66.0 or newer
    final u = await uF, sch = await schF, clk = await clkF;
    final t1 = DateTime.now().millisecondsSinceEpoch;
    return FleetEntry(s, summary: d, health: healthScore(d), update: u, schedule: sch, clock: clk,
        clockSkew: clk == null ? null : clockSkewFrom(clk.now, t0, t1));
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
