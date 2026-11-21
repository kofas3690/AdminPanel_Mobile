import 'api.dart';
import 'health.dart';
import 'profiles.dart';

/// Asks one server for its summary and works out its health. Never throws: a failure is an entry with a [FleetEntry.problem].
Future<FleetEntry> loadFleetEntry(ServerProfile s) async {
  if (s.revoked) return FleetEntry(s, problem: 'revoked');
  final c = PanelClient(s.pairing.host, s.pairing.fingerprint, token: s.pairing.token);
  try {
    final d = await c.summary();
    return FleetEntry(s, summary: d, health: healthScore(d));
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
