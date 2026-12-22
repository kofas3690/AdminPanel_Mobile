import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/cert_proof.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/servers.dart';
import 'package:adminpanel_mobile/store.dart';
import 'servers_test.dart' show MemoryKv;

/// A new certificate keeps the pairing (panel 7.9.79, app 0.75.6). The numbers below are the same as in the panel's
/// tests/test_cert_proof.py, so both sides are checked to compute the same proof.
const token = 'test-token-0123456789', pid = 'a1b2c3d4e5f6', nonce = '00112233445566778899aabbccddeeff';
final fp = '0FC5C6317A65B0C1${'A' * 48}';
const want = '8aa43b838c88f1f2a5c516288172cc5755f1a6ff4e8ef623e4edd2ca47c401b6';

void main() {
  test('the proof is the same as the panel\'s', () {
    expect(certProof(token, pid, nonce, fp), want);
  });

  test('a new certificate is trusted only with the right proof for the certificate of this connection', () {
    Map<String, dynamic> answer(String f, String proof) => {'ok': true, 'data': {'fingerprint': f, 'proof': proof}};
    expect(acceptProof(answer: answer(fp, want), seen: fp, token: token, phoneId: pid, nonce: nonce), fp);
    // fingerprints written with colons or in lower case are the same fingerprint
    final colons = RegExp(r'..').allMatches(fp.toLowerCase()).map((m) => m.group(0)).join(':');
    expect(acceptProof(answer: answer(fp, want.toUpperCase()), seen: colons, token: token, phoneId: pid, nonce: nonce), fp);
    // someone in between shows their own certificate and passes on the panel's proof: refused
    expect(acceptProof(answer: answer(fp, want), seen: 'F' * 64, token: token, phoneId: pid, nonce: nonce), isNull);
    // ...or names their own certificate: their proof cannot be right without the key
    expect(acceptProof(answer: answer('F' * 64, want), seen: 'F' * 64, token: token, phoneId: pid, nonce: nonce), isNull);
    // an old answer for another nonce, another phone or another token: refused
    expect(acceptProof(answer: answer(fp, want), seen: fp, token: token, phoneId: pid, nonce: 'ff' * 16), isNull);
    expect(acceptProof(answer: answer(fp, want), seen: fp, token: token, phoneId: 'ffffffffffff', nonce: nonce), isNull);
    expect(acceptProof(answer: answer(fp, want), seen: fp, token: 'another-token', phoneId: pid, nonce: nonce), isNull);
    expect(acceptProof(answer: {'ok': false}, seen: fp, token: token, phoneId: pid, nonce: nonce), isNull);
    expect(acceptProof(answer: answer('short', want), seen: 'short', token: token, phoneId: pid, nonce: nonce), isNull);
  });

  test('helpers', () {
    expect(sameHex('abc', 'abc'), isTrue);
    expect(sameHex('abc', 'abd'), isFalse);
    expect(sameHex('abc', 'abcd'), isFalse);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(newNonce()), isTrue);
    expect(newNonce(), isNot(newNonce()));
  });

  test('a proved certificate is pinned, and the pairing stays', () async {
    final m = ServerManager(PairingStore(kv: MemoryKv()));
    await m.load();
    final s = await m.addPaired(Pairing('10.77.0.130:9443', 'D1' * 32, 'tok', 'debian1', 'admin', pid, false));
    await m.repin(s.id, fp.toLowerCase());
    final p = m.byId(s.id)!.pairing;
    expect(p.fingerprint, fp);
    expect(p.token, 'tok');
    expect(p.host, '10.77.0.130:9443');
    expect(p.phoneId, pid);
  });
}
