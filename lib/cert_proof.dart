import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'models.dart';

/// A new certificate keeps the pairing (panel 7.9.79, contract section 52; app 0.75.6).
///
/// The phone trusts exactly the certificate it paired with. When the panel makes a new one, the phone asks it to prove
/// that the new certificate is its own: POST /api/mobile/v1/cert/proof {phone_id, nonce}, on a connection that accepts
/// any certificate but carries NOTHING secret (no token). The panel answers the fingerprint of its certificate and an
/// HMAC-SHA256 keyed with the SHA-256 of this phone's token (which the panel stores, and nobody else has). The phone
/// accepts the new fingerprint only when it is the certificate of that same connection AND the proof is what the phone
/// computes itself. Someone in between, with a certificate of their own, cannot make a proof for it.

const certProofLabel = 'adminpanel-cert-proof-v1';

/// The proof the panel should send: HMAC-SHA256, key = SHA-256 of the token as lower-case hex text.
String certProof(String token, String phoneId, String nonce, String fingerprint) {
  final key = utf8.encode(sha256.convert(utf8.encode(token)).toString());
  return Hmac(sha256, key).convert(utf8.encode('$certProofLabel|$phoneId|$nonce|$fingerprint')).toString();
}

/// Compares two hex strings in time that does not depend on where they differ.
bool sameHex(String a, String b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return d == 0;
}

/// The check itself, apart from the network: [seen] is the fingerprint of the certificate on the connection the answer
/// came over. Returns the new fingerprint to pin, or null.
String? acceptProof({required Object? answer, required String seen, required String token, required String phoneId, required String nonce}) {
  final d = envelopeData(answer);
  if (d == null || d['fingerprint'] is! String || d['proof'] is! String) return null;
  final fp = PairPayload.normaliseFingerprint(d['fingerprint'] as String);
  if (fp.length != 64 || fp != PairPayload.normaliseFingerprint(seen)) return null;   // not the certificate of this connection
  return sameHex(certProof(token, phoneId, nonce, fp), (d['proof'] as String).toLowerCase()) ? fp : null;
}

String newNonce([Random? rng]) {
  final r = rng ?? Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

/// Asks the panel at [host] to prove its current certificate. Returns the new fingerprint to pin, or null (no proof, a
/// wrong proof, an older panel, or the panel could not be reached).
Future<String?> proveNewCertificate({required String host, required String phoneId, required String token}) async {
  if (token.isEmpty || !RegExp(r'^[0-9a-f]{12}$').hasMatch(phoneId)) return null;
  final http = HttpClient(context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = const Duration(seconds: 10)
    ..badCertificateCallback = (X509Certificate c, String h, int p) => true;   // read below; nothing secret is sent
  try {
    final nonce = newNonce();
    final req = await http.postUrl(Uri.parse('https://$host/api/mobile/v1/cert/proof')).timeout(const Duration(seconds: 15));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    req.headers.set('Accept', 'application/json');
    req.write(jsonEncode({'phone_id': phoneId, 'nonce': nonce}));
    final res = await req.close().timeout(const Duration(seconds: 20));
    final cert = res.certificate;
    final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
    if (cert == null || res.statusCode != 200 || text.length > 20000) return null;
    final seen = sha256.convert(cert.der).toString().toUpperCase();
    return acceptProof(answer: jsonDecode(text), seen: seen, token: token, phoneId: phoneId, nonce: nonce);
  } catch (_) {
    return null;
  } finally {
    http.close(force: true);
  }
}
