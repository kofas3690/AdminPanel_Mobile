import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/servers.dart';
import 'package:adminpanel_mobile/store.dart';
import 'package:adminpanel_mobile/vpn.dart';
import 'servers_test.dart' show MemoryKv;

/// A panel's port moved (app 0.75.3, panel 7.9.75): Edit, Address changes where the phone reaches the panel while the
/// pairing (certificate, sign-in) stays, and the VPN screen says when a joined server's panel no longer answers.
String fp(String c) => List.filled(64, c).join();
Pairing pr(String host, {String f = 'A'}) => Pairing(host, fp(f), 'tok', 'kofi', 'admin', 'ph_1', false);

void main() {
  test('a typed address is cleaned, or refused', () {
    expect(PairPayload.cleanHost('192.168.109.133:9443'), '192.168.109.133:9443');
    expect(PairPayload.cleanHost('  https://192.168.109.133:9443/ '), '192.168.109.133:9443');
    expect(PairPayload.cleanHost('panel.example.com'), 'panel.example.com');
    expect(PairPayload.cleanHost('[fd00::5]:9443'), '[fd00::5]:9443');
    expect(PairPayload.cleanHost(''), isNull);
    expect(PairPayload.cleanHost('10.0.0.5:99999'), isNull);
    expect(PairPayload.cleanHost('10.0.0.5:0'), isNull);
    expect(PairPayload.cleanHost('10.0.0.5:9443/login.html'), isNull);
    expect(PairPayload.cleanHost('http://10.0.0.5'), isNull);
    expect(PairPayload.cleanHost('a b'), isNull);
  });

  test('moving a server keeps its pairing, and a server named by its address follows it', () async {
    final m = ServerManager(PairingStore(kv: MemoryKv()));
    await m.load();
    final a = await m.addPaired(pr('192.168.109.133:8443'));
    final b = await m.addPaired(pr('10.0.0.9:8443', f: 'B'));
    await m.rename(b.id, 'Backup box');
    expect(await m.moveHost(a.id, 'https://192.168.109.133:9443/'), isNull);
    final moved = m.byId(a.id)!;
    expect(moved.pairing.host, '192.168.109.133:9443');
    expect(moved.pairing.fingerprint, fp('A'));
    expect(moved.pairing.token, 'tok');
    expect(moved.name, '192.168.109.133:9443');
    expect(await m.moveHost(b.id, '10.0.0.9:9443'), isNull);
    expect(m.byId(b.id)!.name, 'Backup box');            // a name the person chose is kept
    expect(await m.moveHost(b.id, '192.168.109.133:9443'), isNotNull);   // another server is there already
    expect(m.byId(b.id)!.pairing.host, '10.0.0.9:9443');
    expect(await m.moveHost(b.id, 'not a host/'), isNotNull);
    expect(await m.moveHost('gone', '10.0.0.1:1'), isNotNull);
    // saved: a new manager on the same store sees the new address
    final again = ServerManager(m.store);
    await again.load();
    expect(again.byId(a.id)!.pairing.host, '192.168.109.133:9443');
  });

  test('a joined server whose panel does not answer is flagged (panel 7.9.75)', () {
    VpnPeer p(Object? panel) => VpnPeer.tryParse({'name': 'debian', 'address': '10.77.0.129', 'panel_url': 'https://10.77.0.129:8443/', 'panel': panel}, 'server')!;
    expect(p('down').panelMissing, isTrue);
    expect(p('not_adminpanel').panelMissing, isTrue);
    expect(p('up').panelMissing, isFalse);
    expect(p('checking').panelMissing, isFalse);
    expect(p(null).panelMissing, isFalse);                // an older panel says nothing
    expect(p('rm -rf').panel, isNull);
  });
}
